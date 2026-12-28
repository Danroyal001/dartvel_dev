import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Owner, 24 Dec 2026, about EatingToday's sign-in: "the same generic login
/// screen you used in all the apps, no uniqueness, no soul, no style, no
/// taste". The default frame showed "Sign in to your account" and two fields
/// on a near-black page: no logo, no name, no words about the app. Every app
/// then drew its own screen to get away from it. The default now carries the
/// identity the app already declares (name, logo, colour, tagline,
/// description), so the zero-config page is the app's and not Dartvel's.
const DVAuthAppearance _kitchen = DVAuthAppearance(
  name: 'Kitchen',
  tagline: 'Dinner, decided.',
  description:
      'Plan the week around what you like to eat and what you have in.',
  brandPanelColor: Color(0xFFC2410C),
);

Future<void> _pump(
  WidgetTester tester,
  Size size,
  DVAuthAppearance appearance, {
  Brightness brightness = .light,
  DVAuthScreen screen = .signIn,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(
        brightness: brightness,
        colorSchemeSeed: const Color(0xFFC2410C),
      ),
      home: Scaffold(
        body: DVAuthFrame(
          appearance: appearance,
          screen: screen,
          children: <Widget>[
            Text(appearance.titleFor(screen)),
            const TextField(),
          ],
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'a wide window is a split hero: the brand fills one side, edge to edge',
    (tester) async {
      await _pump(tester, const Size(1366, 900), _kitchen);
      final Finder panel = find.byKey(const ValueKey('dv-auth-brand-panel'));
      expect(panel, findsOneWidget);
      final Rect box = tester.getRect(panel);
      expect(box.top, 0, reason: 'a panel, not a card floating in the page');
      expect(box.left, 0);
      expect(
        box.height,
        900,
        reason: 'the brand side is as tall as the window',
      );
      expect(box.width, inInclusiveRange(1366 * 0.4, 1366 * 0.6));
      expect(
        find.descendant(of: panel, matching: find.text('Kitchen')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: panel, matching: find.text('Dinner, decided.')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: panel,
          matching: find.textContaining('Plan the week'),
        ),
        findsOneWidget,
      );
      // The form is on the other side, not under the panel.
      expect(
        tester.getRect(find.byType(TextField)).left,
        greaterThan(box.right),
      );
      expect(tester.takeException(), isNull);
    },
  );

  // Seen in a browser at 1366: the brand art's big circle was painted across
  // the form side, because a CustomPaint draws past its own box unless
  // something clips it.
  testWidgets('the brand art stays inside the brand panel and band', (
    tester,
  ) async {
    for (final Size size in const <Size>[Size(1366, 900), Size(390, 844)]) {
      await _pump(tester, size, _kitchen);
      final Finder art = find.byKey(const ValueKey('dv-auth-brand-art'));
      expect(art, findsOneWidget);
      expect(
        find.descendant(of: art, matching: find.byType(ClipRect)),
        findsOneWidget,
        reason: 'at ${size.width}: nothing clips the art to the brand box',
      );
    }
  });

  testWidgets(
    'with no icon the logo is a monogram of the name, never an empty space',
    (tester) async {
      await _pump(
        tester,
        const Size(1366, 900),
        const DVAuthAppearance(name: 'Eating Today'),
      );
      expect(find.byKey(const ValueKey('dv-auth-logo')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('dv-auth-logo')),
          matching: find.text('ET'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a phone gets the brand as a header above the form, logo, name and tagline',
    (tester) async {
      await _pump(tester, const Size(390, 844), _kitchen);
      final Finder header = find.byKey(const ValueKey('dv-auth-brand-header'));
      expect(header, findsOneWidget);
      expect(find.byKey(const ValueKey('dv-auth-brand-panel')), findsNothing);
      expect(
        find.descendant(
          of: header,
          matching: find.byKey(const ValueKey('dv-auth-logo')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: header, matching: find.text('Kitchen')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: header, matching: find.text('Dinner, decided.')),
        findsOneWidget,
      );
      final Rect headerBox = tester.getRect(header);
      expect(
        headerBox.width,
        390,
        reason: 'a band across the screen, in the brand colour',
      );
      expect(
        tester.getRect(find.byType(TextField)).top,
        greaterThan(headerBox.bottom),
      );
      final DecoratedBox band = tester.widget<DecoratedBox>(
        find.descendant(of: header, matching: find.byType(DecoratedBox)).first,
      );
      expect(
        (band.decoration as BoxDecoration).gradient ??
            (band.decoration as BoxDecoration).color,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'the brand colour is the panel colour, with text that reads on it',
    (tester) async {
      await _pump(tester, const Size(1366, 900), _kitchen);
      final Text name = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('dv-auth-brand-panel')),
          matching: find.text('Kitchen'),
        ),
      );
      expect(
        name.style?.color,
        Colors.white,
        reason: '#C2410C is dark: the name is white on it',
      );
    },
  );

  testWidgets('no filler copy: an app that declared no tagline shows none', (
    tester,
  ) async {
    await _pump(
      tester,
      const Size(1366, 900),
      const DVAuthAppearance(name: 'Ledger'),
    );
    expect(find.text('A place for what matters to you.'), findsNothing);
    expect(find.text('Ledger'), findsWidgets);
  });

  test('the pages are named after the app', () {
    expect(_kitchen.titleFor(DVAuthScreen.signIn), 'Sign in to Kitchen');
    expect(
      _kitchen.titleFor(DVAuthScreen.signUp),
      'Create your Kitchen account',
    );
    // No name declared: the plain wording, never "Sign in to Welcome".
    expect(
      const DVAuthAppearance().titleFor(DVAuthScreen.signIn),
      'Sign in to your account',
    );
  });

  for (final Size size in const <Size>[
    Size(320, 640),
    Size(390, 844),
    Size(1024, 768),
    Size(1366, 900),
  ]) {
    for (final Brightness brightness in Brightness.values) {
      testWidgets(
        'lays out at ${size.width.toInt()} in ${brightness.name} with nothing clipped',
        (tester) async {
          await _pump(
            tester,
            size,
            _kitchen,
            brightness: brightness,
            screen: .signUp,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Create your Kitchen account'), findsOneWidget);
        },
      );
    }
  }
}
