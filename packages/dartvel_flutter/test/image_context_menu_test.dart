// A right-click on an image is about the image.
//
// Owner, 1 Dec 2026: "images should have a proper image context menu, not the
// generic one". The browser's own menu is off so Flutter's can show, so an
// image right-clicked on a Dartvel page offered only the page's selection
// items. Now it offers what a browser does: open it in a new tab, save it,
// copy its address -- and the page's items stay under them.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

late List<String> clipboard;
late List<String> opened;
late List<String> saved;

const String photo = 'https://example.com/work/nails.jpg';

Future<void> pumpPage(WidgetTester tester, Widget body) async {
  final GoRouter router = GoRouter(
    initialLocation: '/',
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext c, GoRouterState s) => DVPageShell(
          spec: const DVPageScaffoldSpec(),
          child: Center(child: body),
        ),
      ),
    ],
  );
  DVNavigation.attach(router);
  addTearDown(DVNavigation.detach);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
}

Future<void> rightClick(WidgetTester tester, Finder target) async {
  final TestGesture mouse = await tester.startGesture(
    tester.getCenter(target),
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await mouse.up();
  await tester.pumpAndSettle();
}

Widget image() => DVBox.image(
      const DVImage.network(photo, alt: 'Almond nails with gold tips'),
      width: 200,
      height: 200,
    );

/// A right-click is a desktop browser's: its menu lists every item, where a
/// phone's toolbar tucks the third under an overflow button.
final TargetPlatformVariant desktop = TargetPlatformVariant.only(TargetPlatform.linux);

void main() {
  setUp(() {
    DVBrowserMenu.debugIsWeb = true;
    clipboard = <String>[];
    opened = <String>[];
    saved = <String>[];
    DVLinkOpener.install((String url, {bool newTab = false}) => opened.add('${newTab ? 'beside ' : ''}$url'));
    DVImageSaver.install((String url, String name) => saved.add('$name <- $url'));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform,
        (MethodCall call) async {
      if (call.method == 'Clipboard.setData') clipboard.add((call.arguments as Map)['text'] as String);
      return null;
    });
  });

  tearDown(() {
    DVBrowserMenu.debugReset();
    DVLinkOpener.reset();
    DVImageSaver.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('a right-click on an image offers the image\'s own actions, above the page\'s', (WidgetTester tester) async {
    await pumpPage(tester, image());
    await rightClick(tester, find.byType(DVImageRender));
    expect(find.text('Open image in a new tab'), findsOneWidget);
    expect(find.text('Save image'), findsOneWidget);
    expect(find.text('Copy image address'), findsOneWidget);
    expect(find.text('More'), findsOneWidget, reason: 'the page\'s own items stay');
    // Closed by a click elsewhere, as a reader closes it.
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.text('Save image'), findsNothing);
  }, variant: desktop);

  testWidgets('each item does what it says, with the image\'s address', (WidgetTester tester) async {
    await pumpPage(tester, image());
    await rightClick(tester, find.byType(DVImageRender));
    await tester.tap(find.text('Copy image address'));
    await tester.pumpAndSettle();
    expect(clipboard.single, photo);

    await rightClick(tester, find.byType(DVImageRender));
    await tester.tap(find.text('Open image in a new tab'));
    await tester.pumpAndSettle();
    expect(opened.single, 'beside $photo');

    await rightClick(tester, find.byType(DVImageRender));
    await tester.tap(find.text('Save image'));
    await tester.pumpAndSettle();
    expect(saved.single, 'nails.jpg <- $photo');
  }, variant: desktop);

  testWidgets('a right-click elsewhere on the page gets no image items', (WidgetTester tester) async {
    await pumpPage(tester, Column(mainAxisSize: MainAxisSize.min, children: [image(), const DVText('Some words')]));
    await rightClick(tester, find.byType(DVImageRender));
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    await rightClick(tester, find.text('Some words'));
    expect(find.text('Save image'), findsNothing);
  }, variant: desktop);
}
