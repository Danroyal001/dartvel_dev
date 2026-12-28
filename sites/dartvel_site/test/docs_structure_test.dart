// The docs hold together: every page is reachable from every other, each
// renders all of its sections at desktop and phone width, and two live copies
// of a page (which a link preview makes) both keep their sections.
import 'package:dartvel_site/components/docs.dart';
import 'package:dartvel_site/components/docs_page_info.dart';
import 'package:dartvel_site/dartvel_client/dartvel_client.dart';
import 'package:dartvel_site/pages/_layout.dart';
import 'package:dartvel_site/pages/docs/_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Each docs page's generated widget and deferred loader, by path.
final Map<String, (Widget Function(), Future<void> Function())> docsWidgets =
    <String, (Widget Function(), Future<void> Function())>{
  '/docs': (() => const DocsPageGeneratedPage(), DocsPageGeneratedPage.loadLibrary),
  '/docs/adopting': (() => const DocsAdoptingPageGeneratedPage(), DocsAdoptingPageGeneratedPage.loadLibrary),
  '/docs/existing-native-apps': (() => const DocsExistingNativeAppsPageGeneratedPage(), DocsExistingNativeAppsPageGeneratedPage.loadLibrary),
  '/docs/dev-client': (() => const DocsDevClientPageGeneratedPage(), DocsDevClientPageGeneratedPage.loadLibrary),
  '/docs/ui': (() => const DocsUiPageGeneratedPage(), DocsUiPageGeneratedPage.loadLibrary),
  '/docs/class-widgets': (() => const DocsClassWidgetsPageGeneratedPage(), DocsClassWidgetsPageGeneratedPage.loadLibrary),
  '/docs/routing': (() => const DocsRoutingPageGeneratedPage(), DocsRoutingPageGeneratedPage.loadLibrary),
  '/docs/state': (() => const DocsStatePageGeneratedPage(), DocsStatePageGeneratedPage.loadLibrary),
  '/docs/accessibility': (() => const DocsAccessibilityPageGeneratedPage(), DocsAccessibilityPageGeneratedPage.loadLibrary),
  '/docs/shortcuts': (() => const DocsShortcutsPageGeneratedPage(), DocsShortcutsPageGeneratedPage.loadLibrary),
  '/docs/localization': (() => const DocsLocalizationPageGeneratedPage(), DocsLocalizationPageGeneratedPage.loadLibrary),
  '/docs/models': (() => const DocsModelsPageGeneratedPage(), DocsModelsPageGeneratedPage.loadLibrary),
  '/docs/database': (() => const DocsDatabasePageGeneratedPage(), DocsDatabasePageGeneratedPage.loadLibrary),
  '/docs/forms': (() => const DocsFormsPageGeneratedPage(), DocsFormsPageGeneratedPage.loadLibrary),
  '/docs/search': (() => const DocsSearchPageGeneratedPage(), DocsSearchPageGeneratedPage.loadLibrary),
  '/docs/sync': (() => const DocsSyncPageGeneratedPage(), DocsSyncPageGeneratedPage.loadLibrary),
  '/docs/import-export': (() => const DocsImportExportPageGeneratedPage(), DocsImportExportPageGeneratedPage.loadLibrary),
  '/docs/change-capture': (() => const DocsChangeCapturePageGeneratedPage(), DocsChangeCapturePageGeneratedPage.loadLibrary),
  '/docs/backend-functions': (() => const DocsBackendFunctionsPageGeneratedPage(), DocsBackendFunctionsPageGeneratedPage.loadLibrary),
  '/docs/auth': (() => const DocsAuthPageGeneratedPage(), DocsAuthPageGeneratedPage.loadLibrary),
  '/docs/authorization': (() => const DocsAuthorizationPageGeneratedPage(), DocsAuthorizationPageGeneratedPage.loadLibrary),
  '/docs/queues': (() => const DocsQueuesPageGeneratedPage(), DocsQueuesPageGeneratedPage.loadLibrary),
  '/docs/workers': (() => const DocsWorkersPageGeneratedPage(), DocsWorkersPageGeneratedPage.loadLibrary),
  '/docs/cache': (() => const DocsCachePageGeneratedPage(), DocsCachePageGeneratedPage.loadLibrary),
  '/docs/notifications': (() => const DocsNotificationsPageGeneratedPage(), DocsNotificationsPageGeneratedPage.loadLibrary),
  '/docs/storage': (() => const DocsStoragePageGeneratedPage(), DocsStoragePageGeneratedPage.loadLibrary),
  '/docs/media': (() => const DocsMediaPageGeneratedPage(), DocsMediaPageGeneratedPage.loadLibrary),
  '/docs/http': (() => const DocsHttpPageGeneratedPage(), DocsHttpPageGeneratedPage.loadLibrary),
  '/docs/ai': (() => const DocsAiPageGeneratedPage(), DocsAiPageGeneratedPage.loadLibrary),
  '/docs/webhooks': (() => const DocsWebhooksPageGeneratedPage(), DocsWebhooksPageGeneratedPage.loadLibrary),
  '/docs/graphql': (() => const DocsGraphqlPageGeneratedPage(), DocsGraphqlPageGeneratedPage.loadLibrary),
  '/docs/platform-api': (() => const DocsPlatformApiPageGeneratedPage(), DocsPlatformApiPageGeneratedPage.loadLibrary),
  '/docs/edge-security': (() => const DocsEdgeSecurityPageGeneratedPage(), DocsEdgeSecurityPageGeneratedPage.loadLibrary),
  '/docs/tenancy': (() => const DocsTenancyPageGeneratedPage(), DocsTenancyPageGeneratedPage.loadLibrary),
  '/docs/privacy': (() => const DocsPrivacyPageGeneratedPage(), DocsPrivacyPageGeneratedPage.loadLibrary),
  '/docs/building': (() => const DocsBuildingPageGeneratedPage(), DocsBuildingPageGeneratedPage.loadLibrary),
  '/docs/web-hosting': (() => const DocsWebHostingPageGeneratedPage(), DocsWebHostingPageGeneratedPage.loadLibrary),
  '/docs/deploying': (() => const DocsDeployingPageGeneratedPage(), DocsDeployingPageGeneratedPage.loadLibrary),
  '/docs/secrets': (() => const DocsSecretsPageGeneratedPage(), DocsSecretsPageGeneratedPage.loadLibrary),
  '/docs/testing': (() => const DocsTestingPageGeneratedPage(), DocsTestingPageGeneratedPage.loadLibrary),
  '/docs/monitoring': (() => const DocsMonitoringPageGeneratedPage(), DocsMonitoringPageGeneratedPage.loadLibrary),
  '/docs/opentelemetry': (() => const DocsOpenTelemetryPageGeneratedPage(), DocsOpenTelemetryPageGeneratedPage.loadLibrary),
  '/docs/releases': (() => const DocsReleasesPageGeneratedPage(), DocsReleasesPageGeneratedPage.loadLibrary),
  '/docs/billing': (() => const DocsBillingPageGeneratedPage(), DocsBillingPageGeneratedPage.loadLibrary),
  '/docs/modules': (() => const DocsModulesPageGeneratedPage(), DocsModulesPageGeneratedPage.loadLibrary),
  '/docs/devices': (() => const DocsDevicesPageGeneratedPage(), DocsDevicesPageGeneratedPage.loadLibrary),
  '/docs/native-access': (() => const DocsNativeAccessPageGeneratedPage(), DocsNativeAccessPageGeneratedPage.loadLibrary),
  '/docs/media-3d': (() => const DocsMedia3dPageGeneratedPage(), DocsMedia3dPageGeneratedPage.loadLibrary),
  '/docs/dv-language': (() => const DocsDvLanguagePageGeneratedPage(), DocsDvLanguagePageGeneratedPage.loadLibrary),
  '/docs/cli': (() => const DocsCliPageGeneratedPage(), DocsCliPageGeneratedPage.loadLibrary),
  '/docs/agents': (() => const DocsAgentsPageGeneratedPage(), DocsAgentsPageGeneratedPage.loadLibrary),
  '/docs/updates': (() => const DocsUpdatesPageGeneratedPage(), DocsUpdatesPageGeneratedPage.loadLibrary),
  '/docs/studio': (() => const DocsStudioPageGeneratedPage(), DocsStudioPageGeneratedPage.loadLibrary),
  '/docs/cloud-builds': (() => const DocsCloudBuildsPageGeneratedPage(), DocsCloudBuildsPageGeneratedPage.loadLibrary),
  '/docs/upgrading': (() => const DocsUpgradingPageGeneratedPage(), DocsUpgradingPageGeneratedPage.loadLibrary),
  '/docs/ssr-first': (() => const DocsSsrFirstPageGeneratedPage(), DocsSsrFirstPageGeneratedPage.loadLibrary),
  '/docs/analytics': (() => const DocsAnalyticsPageGeneratedPage(), DocsAnalyticsPageGeneratedPage.loadLibrary),
  '/docs/changelog': (() => const DocsChangelogPageGeneratedPage(), DocsChangelogPageGeneratedPage.loadLibrary),
};

/// The site's chrome around every docs page, the way the generated router
/// wraps it: the site layout outside, the docs layout inside.
GoRouter docsRouter(String initial) => GoRouter(
      initialLocation: initial,
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (BuildContext context, GoRouterState state) =>
              const Scaffold(body: Text('home')),
        ),
        for (final MapEntry<String, (Widget Function(), Future<void> Function())> e
            in docsWidgets.entries)
          GoRoute(
            path: e.key,
            builder: (BuildContext context, GoRouterState state) => Scaffold(
              body: Layout(child: DocsLayout(child: e.value.$1())),
            ),
          ),
      ],
    );

Future<void> settle(WidgetTester tester) async {
  for (int i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Scrolls every vertical scroller on screen to its end and back, the way a
/// reader goes down the page. A DVBox list longer than 24 builds each row
/// once it comes near the screen and keeps it (DVNearScreen), so a row past
/// the first screens exists only after the page has been scrolled to it.
Future<void> scrollThrough(WidgetTester tester) async {
  final List<ScrollableState> scrollers = tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .where((ScrollableState s) => s.position.axis == Axis.vertical)
      .toList();
  for (final ScrollableState scroller in scrollers) {
    final ScrollPosition position = scroller.position;
    while (position.pixels < position.maxScrollExtent) {
      position.jumpTo((position.pixels + position.viewportDimension)
          .clamp(0, position.maxScrollExtent)
          .toDouble());
      await tester.pump();
    }
    position.jumpTo(0);
    await tester.pump();
  }
}

Future<GoRouter> pumpDocs(WidgetTester tester, String path, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final GoRouter router = docsRouter(path);
  // DVNavLink navigates through DV.Navigation, which drives this router.
  DVNavigation.attach(router);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await settle(tester);
  return router;
}

void main() {
  setUpAll(() async {
    for (final (Widget Function(), Future<void> Function()) page
        in docsWidgets.values) {
      await page.$2();
    }
  });
  setUp(dvResetDeferredPages);
  tearDown(DVNavigation.detach);

  test('every docs route is in the navigation, and every entry is a route', () {
    final Set<String> routed = <String>{
      for (final DVRouteInfo route in dartvelRouteManifest)
        if (route.path == '/docs' || route.path.startsWith('/docs/'))
          route.path,
    };
    expect(<String>{for (final DocsPageInfo p in kDocsPages) p.path}, routed);
    expect(docsWidgets.keys.toSet(), routed);
  });

  test('each group sits together in the sidebar', () {
    final List<String> order = <String>[
      for (final DocsPageInfo p in kDocsPages) p.group,
    ];
    for (final String group in docsGroups) {
      final int first = order.indexOf(group);
      final int last = order.lastIndexOf(group);
      expect(order.sublist(first, last + 1).every((String g) => g == group),
          isTrue, reason: '$group is split');
    }
  });

  for (final (String name, Size size) in <(String, Size)>[
    ('desktop', const Size(1440, 900)),
    ('phone', const Size(390, 844)),
  ]) {
    for (final String path in docsWidgets.keys) {
      testWidgets('$path renders every section on a $name', (WidgetTester tester) async {
        await pumpDocs(tester, path, size);
        await scrollThrough(tester);
        expect(tester.takeException(), isNull);
        final List<DocsSection> sections = tester
            .widgetList<DocsSection>(find.byType(DocsSection, skipOffstage: false))
            .toList();
        expect(sections, isNotEmpty);
        for (final DocsSection section in sections) {
          // As drawn: a command in a title is backticked in the source and
          // set as code, without the backticks, on the page.
          expect(
              find.text(section.title.replaceAll('`', ''),
                  findRichText: true, skipOffstage: false),
              findsWidgets,
              reason: section.id);
        }
        expect(find.byType(DocsOnThisPage, skipOffstage: false), findsOneWidget);
        expect(find.byType(DocsPager, skipOffstage: false), findsOneWidget);
      });
    }
  }

  testWidgets('two live copies of every page both keep their sections',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(2400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (Widget Function() build, _) in docsWidgets.values) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Row(children: <Widget>[
            Expanded(child: build()),
            Expanded(child: build()),
          ]),
        ),
      ));
      await settle(tester);
      expect(tester.takeException(), isNull);
      final int sections =
          find.byType(DocsSection, skipOffstage: false).evaluate().length;
      expect(sections, greaterThan(0));
      expect(sections.isEven, isTrue);
      expect(find.byType(DocsOnThisPage, skipOffstage: false), findsNWidgets(2));
    }
  });

  testWidgets('the sidebar reaches every page', (WidgetTester tester) async {
    final GoRouter router = await pumpDocs(tester, '/docs', const Size(1440, 900));
    for (final DocsPageInfo page in kDocsPages.reversed) {
      final Finder link = find.descendant(
        of: find.byType(DocsNav),
        matching: find.text(page.title),
      );
      await tester.ensureVisible(link);
      await tester.tap(link);
      await settle(tester);
      expect(router.routerDelegate.currentConfiguration.uri.path, page.path);
    }
  });

  testWidgets('next and previous walk the pages in order', (WidgetTester tester) async {
    final GoRouter router = await pumpDocs(tester, '/docs', const Size(1440, 900));
    for (int i = 1; i < kDocsPages.length; i++) {
      await scrollThrough(tester);
      final Finder next = find.descendant(
        of: find.byType(DocsPager),
        matching: find.text(kDocsPages[i].title),
      );
      await tester.ensureVisible(next);
      await settle(tester);
      await tester.tap(next);
      await settle(tester);
      expect(router.routerDelegate.currentConfiguration.uri.path,
          kDocsPages[i].path);
    }
    expect(find.descendant(of: find.byType(DocsPager), matching: find.text('NEXT')),
        findsNothing, reason: 'the last page has no next');
  });

  testWidgets('on a phone the menu opens and reaches a page', (WidgetTester tester) async {
    final GoRouter router = await pumpDocs(tester, '/docs', const Size(390, 844));
    expect(find.byType(DocsNav), findsNothing);
    await tester.tap(find.text('Docs menu'));
    await settle(tester);
    expect(find.byType(DocsNav), findsOneWidget);
    // The menu folds its groups, so open the one the page is in.
    await tester.tap(find.descendant(
        of: find.byType(DocsNav), matching: find.text('BACKEND')));
    await settle(tester);
    final Finder link = find.descendant(
        of: find.byType(DocsNav), matching: find.text('Queues and jobs'));
    await tester.ensureVisible(link);
    await tester.tap(link);
    await settle(tester);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/docs/queues');
    expect(find.byType(DocsNav), findsNothing, reason: 'the menu closes');
  });

  testWidgets('a contents entry scrolls to its section', (WidgetTester tester) async {
    final ScrollController controller = ScrollController();
    late BuildContext inner;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DocsAnchors(
          ids: const <String>['a', 'b', 'c'],
          builder: (BuildContext context, Map<String, GlobalKey> keys) {
            inner = context;
            return SingleChildScrollView(
              controller: controller,
              child: Column(children: <Widget>[
                for (final String id in <String>['a', 'b', 'c'])
                  SizedBox(key: keys[id], height: 1200, child: Text(id)),
              ]),
            );
          },
        ),
      ),
    ));
    expect(controller.offset, 0);
    dvDocsGoTo(inner, 'c');
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(1200));
    expect(() => dvDocsGoTo(inner, 'missing'), returnsNormally);
  });
}
