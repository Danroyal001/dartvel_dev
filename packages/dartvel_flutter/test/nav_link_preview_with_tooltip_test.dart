// A link's preview and its tooltip are one thing, not a choice.
//
// The owner's report (1 Dec 2026, Dor Xtra site): resting just beside a link's
// words showed the preview card, resting on the words showed the tooltip, and
// never both. The card's address line is where the tooltip belongs: "/services
// (Nails, lashes, massage)" says where the link goes and what is there.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const String tip = 'Nails, lashes, massage';

Future<void> pumpPage(WidgetTester tester, Widget link) async {
  final GoRouter router = GoRouter(
    initialLocation: '/',
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext c, GoRouterState s) => Scaffold(body: Center(child: link)),
      ),
      GoRoute(
        path: '/services',
        builder: (BuildContext c, GoRouterState s) => const Scaffold(body: Text('services page')),
      ),
    ],
  );
  DVNavigation.attach(router);
  addTearDown(DVNavigation.detach);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pump();
}

Future<void> restOn(WidgetTester tester, Offset position) async {
  final TestGesture mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  await tester.pump();
  await mouse.moveTo(position);
  // Past the tooltip's wait and the preview's, then the idle task that builds it.
  await tester.pump(dvLinkPreviewDelay);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
  await tester.pump();
}

void main() {
  setUp(() {
    DVRoutePreviews.clear();
    DVRoutePreviews.register('/services', (BuildContext context) => const Text('the services preview'));
  });

  testWidgets('resting on the words of a link with a tooltip shows the preview, carrying the tooltip', (tester) async {
    await pumpPage(
      tester,
      DVNavLink(
        to: const DVRouteTarget('/services'),
        preload: DVLinkPreload.none,
        child: DVText('Services').modifier(const DVModifier().tooltip(tip)),
      ),
    );
    await restOn(tester, tester.getCenter(find.text('Services')));
    expect(find.text('the services preview'), findsOneWidget, reason: 'the preview opens on the words too');
    expect(find.text('/services ($tip)'), findsOneWidget, reason: 'the address line carries the tooltip');
    expect(find.text(tip), findsNothing, reason: 'no separate tooltip bubble competing with the card');
  });

  testWidgets('resting beside the words shows the same card', (tester) async {
    await pumpPage(
      tester,
      DVNavLink(
        to: const DVRouteTarget('/services'),
        preload: DVLinkPreload.none,
        padding: const EdgeInsets.all(20),
        child: DVText('Services').modifier(const DVModifier().tooltip(tip)),
      ),
    );
    final Rect link = tester.getRect(find.byType(DVNavLink));
    await restOn(tester, link.topLeft + const Offset(4, 4));
    expect(find.text('/services ($tip)'), findsOneWidget);
  });

  testWidgets('a link named by semanticLabel carries that name', (tester) async {
    await pumpPage(
      tester,
      const DVNavLink(
        to: DVRouteTarget('/services'),
        preload: DVLinkPreload.none,
        semanticLabel: 'All our services',
        child: DVText('Services'),
      ),
    );
    await restOn(tester, tester.getCenter(find.text('Services')));
    expect(find.text('/services (All our services)'), findsOneWidget);
  });

  testWidgets('a link whose only name is its words shows just the address', (tester) async {
    await pumpPage(
      tester,
      const DVNavLink(to: DVRouteTarget('/services'), preload: DVLinkPreload.none, child: DVText('Services')),
    );
    await restOn(tester, tester.getCenter(find.text('Services')));
    expect(find.text('/services'), findsOneWidget, reason: 'repeating the words the reader is resting on adds nothing');
  });
}
