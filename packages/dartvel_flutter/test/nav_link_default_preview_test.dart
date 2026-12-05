// Every DVNavLink previews by default (owner, 4 Dec 2026: "every DVNavLink
// must show preview by default").
//
// The card only appeared for a route with a registered page preview, so a
// link to GitHub, a CV PDF, a contact card or an email address -- most of the
// links on a portfolio page -- showed nothing on hover. Now a bare link, with
// no preview configured anywhere, shows a card for every kind of
// destination: a route without a registered preview, another site (filled in
// from the app's server), a file and a mailto address. The only way to turn
// it off is `preview: DVLinkPreview.none`.
import 'package:dartvel_core/dartvel.dart' show DVLinkPreviewData;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final List<String> asked = <String>[];

Future<void> pump(WidgetTester tester, Widget subject) async {
  final GoRouter router = GoRouter(
    initialLocation: '/',
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext context, GoRouterState state) =>
            Scaffold(body: SelectionArea(child: Center(child: subject))),
      ),
      GoRoute(
        path: '/elsewhere',
        builder: (BuildContext context, GoRouterState state) =>
            const Scaffold(body: Text('elsewhere page')),
      ),
    ],
  );
  DVNavigation.attach(router);
  addTearDown(DVNavigation.detach);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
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

void main() {
  setUp(() {
    DVRoutePreviews.clear();
    DVLinkSummaries.reset();
    asked.clear();
    DVLinkSummaries.load = (String href) async {
      asked.add(href);
      if (href == 'https://github.com/Danroyal001/dartvel_dev') {
        return const DVLinkPreviewData(
          url: 'https://github.com/Danroyal001/dartvel_dev',
          title: "Danroyal001/dartvel_dev: Flutter's Laravel",
          description: 'Contribute to Danroyal001/dartvel_dev on GitHub.',
          siteName: 'GitHub',
        );
      }
      return null;
    };
  });
  tearDown(() {
    DVRoutePreviews.clear();
    DVLinkSummaries.reset();
  });

  testWidgets('a route with no registered preview shows a card with its address',
      (WidgetTester tester) async {
    await pump(
      tester,
      const DVNavLink(to: DVRouteTarget('/elsewhere'), child: DVText('Go elsewhere')),
    );
    await rest(tester, 'Go elsewhere');
    expect(find.byType(DVLinkSummaryPreview), findsOneWidget);
    expect(find.textContaining('/elsewhere'), findsOneWidget);
    // Not the page: nothing was registered to build it.
    expect(find.text('elsewhere page'), findsNothing);
  });

  testWidgets('a link to another site shows what the site says about itself',
      (WidgetTester tester) async {
    await pump(
      tester,
      const DVNavLink.external('https://github.com/Danroyal001/dartvel_dev',
          child: DVText('Source on GitHub')),
    );
    await rest(tester, 'Source on GitHub');
    expect(asked, <String>['https://github.com/Danroyal001/dartvel_dev']);
    expect(find.text("Danroyal001/dartvel_dev: Flutter's Laravel"), findsOneWidget);
    expect(find.text('Contribute to Danroyal001/dartvel_dev on GitHub.'),
        findsOneWidget);
    expect(find.text('GitHub · Web page'), findsOneWidget);
    expect(find.text('https://github.com/Danroyal001/dartvel_dev'), findsOneWidget);
  });

  testWidgets('a site the server could not read still gets its address card',
      (WidgetTester tester) async {
    await pump(
      tester,
      const DVNavLink.external('https://www.credly.com/badges/abc',
          child: DVText('Verify on Credly')),
    );
    await rest(tester, 'Verify on Credly');
    expect(find.byType(DVLinkSummaryPreview), findsOneWidget);
    expect(find.text('https://www.credly.com/badges/abc'), findsOneWidget);
  });

  testWidgets('a PDF says it is a PDF, and nothing is fetched for it',
      (WidgetTester tester) async {
    await pump(
      tester,
      const DVNavLink.external('/files/cv.pdf', child: DVText('Download the CV')),
    );
    await rest(tester, 'Download the CV');
    expect(find.text('PDF document'), findsOneWidget);
    expect(find.text('/files/cv.pdf'), findsOneWidget);
    expect(asked, isEmpty);
  });

  testWidgets('a mailto link shows the address', (WidgetTester tester) async {
    await pump(
      tester,
      const DVNavLink.external('mailto:hello@sigmadev.digital',
          child: DVText('Email us')),
    );
    await rest(tester, 'Email us');
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('hello@sigmadev.digital'), findsOneWidget);
    expect(asked, isEmpty);
  });

  testWidgets('DVLinkPreview.none turns it off', (WidgetTester tester) async {
    await pump(
      tester,
      const DVNavLink.external('https://github.com/Danroyal001/dartvel_dev',
          preview: DVLinkPreview.none, child: DVText('Quiet link')),
    );
    await rest(tester, 'Quiet link');
    expect(find.byType(DVLinkSummaryPreview), findsNothing);
    expect(asked, isEmpty);
  });

  testWidgets('a long press shows the card where there is no pointer',
      (WidgetTester tester) async {
    await pump(
      tester,
      const DVNavLink.external('https://github.com/Danroyal001/dartvel_dev',
          child: DVText('Source on GitHub')),
    );
    await tester.longPress(find.text('Source on GitHub'));
    await tester.pump();
    await tester.pump();
    expect(find.text("Danroyal001/dartvel_dev: Flutter's Laravel"), findsOneWidget);
  });

  testWidgets('a keyboard focus shows the card, and moving on takes it away',
      (WidgetTester tester) async {
    await pump(
      tester,
      const Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          DVNavLink.external('https://github.com/Danroyal001/dartvel_dev',
              child: DVText('Source on GitHub')),
          DVNavLink.external('mailto:hello@sigmadev.digital',
              child: DVText('Email us')),
        ],
      ),
    );
    // The page's selectable region takes the first Tab, as on a real page.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    if ('${FocusManager.instance.primaryFocus}'.contains('SelectableRegion')) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    }
    await tester.pump(dvLinkPreviewDelay + const Duration(milliseconds: 50));
    await tester.idle();
    await tester.pump();
    await tester.pump();
    expect(find.text("Danroyal001/dartvel_dev: Flutter's Laravel"), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(find.text("Danroyal001/dartvel_dev: Flutter's Laravel"), findsNothing);
  });

  testWidgets('the card is not read into the page by a screen reader',
      (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await pump(
      tester,
      const DVNavLink.external('https://github.com/Danroyal001/dartvel_dev',
          child: DVText('Source on GitHub')),
    );
    await rest(tester, 'Source on GitHub');
    expect(find.bySemanticsLabel(RegExp("Flutter's Laravel")), findsNothing);
    semantics.dispose();
  });
}
