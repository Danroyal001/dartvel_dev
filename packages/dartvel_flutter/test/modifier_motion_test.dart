// Motion polish, as modifiers: a card that lifts under the mouse, a control
// that gives under a press, a hero that tilts toward the pointer, layered
// depth, a focus ring in the app's own colour, staggered reveals and page
// transitions.
//
// Three promises hold for every one of them, and are what these tests are
// for:
//
// * reduced motion (the system setting or DV.Accessibility) turns the
//   movement off, and so does `DVMotion(enabled: false)`;
// * nothing moves in layout: only transform and opacity change, so a sibling
//   never shifts and the box keeps its size (no layout shift);
// * a keyboard or screen reader meets exactly the same control: the same
//   semantics, the same tooltip, the same focus order.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const Key _box = ValueKey<String>('box');
const Key _below = ValueKey<String>('below');

Widget _page(Widget child, {bool reduced = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(800, 600),
          disableAnimations: reduced,
        ),
        child: Scaffold(
          body: Column(
            crossAxisAlignment: .start,
            children: <Widget>[
              Padding(padding: const .all(40), child: child),
              const SizedBox(key: _below, width: 40, height: 40),
            ],
          ),
        ),
      ),
    );

Widget _card(DVModifier modifier) => KeyedSubtree(
      key: _box,
      child: DVBox(const DVText('Lashes'), modifier.width(200).height(120)),
    );

/// The transform the motion layer paints with, or identity when there is none.
Matrix4 _pose(WidgetTester tester) {
  final Finder layer = find.byKey(const ValueKey<String>('dv-motion'));
  if (layer.evaluate().isEmpty) return Matrix4.identity();
  return tester.widget<Transform>(layer).transform;
}

bool _isIdentity(Matrix4 matrix) {
  final Matrix4 identity = Matrix4.identity();
  for (int index = 0; index < 16; index++) {
    if ((matrix.storage[index] - identity.storage[index]).abs() > 1e-6) {
      return false;
    }
  }
  return true;
}

double _translateY(Matrix4 matrix) => matrix.getTranslation().y;

Future<TestGesture> _mouseAt(WidgetTester tester, Offset at) async {
  final TestGesture pointer =
      await tester.createGesture(kind: PointerDeviceKind.mouse);
  await pointer.addPointer(location: const Offset(1, 1));
  addTearDown(pointer.removePointer);
  await tester.pump();
  await pointer.moveTo(at);
  await tester.pumpAndSettle();
  return pointer;
}

void main() {
  tearDown(() => DVMotion.app = const DVMotion());

  group('lift on hover', () {
    testWidgets('the box rises under the mouse and settles back',
        (WidgetTester tester) async {
      await tester.pumpWidget(_page(_card(const DVModifier().liftOnHover())));
      expect(_isIdentity(_pose(tester)), isTrue, reason: 'at rest it is flat');

      final TestGesture mouse =
          await _mouseAt(tester, tester.getCenter(find.byKey(_box)));
      expect(_translateY(_pose(tester)), closeTo(-const DVMotion().hoverLift, 0.01));

      await mouse.moveTo(const Offset(790, 590));
      await tester.pumpAndSettle();
      expect(_isIdentity(_pose(tester)), isTrue);
    });

    testWidgets('the distance comes from the app default unless given',
        (WidgetTester tester) async {
      DVMotion.app = const DVMotion(hoverLift: 6);
      await tester.pumpWidget(_page(_card(const DVModifier().liftOnHover())));
      await _mouseAt(tester, tester.getCenter(find.byKey(_box)));
      expect(_translateY(_pose(tester)), closeTo(-6, 0.01));
    });

    testWidgets('a sibling never moves and the box keeps its size',
        (WidgetTester tester) async {
      await tester.pumpWidget(_page(_card(const DVModifier().liftOnHover())));
      final Offset belowBefore = tester.getTopLeft(find.byKey(_below));
      final Size sizeBefore =
          tester.renderObject<RenderBox>(find.byKey(_box)).size;

      await _mouseAt(tester, tester.getCenter(find.byKey(_box)));

      expect(tester.getTopLeft(find.byKey(_below)), belowBefore);
      expect(tester.renderObject<RenderBox>(find.byKey(_box)).size, sizeBefore);
    });

    testWidgets('a touch never lifts it', (WidgetTester tester) async {
      await tester.pumpWidget(_page(_card(const DVModifier().liftOnHover())));
      final TestGesture finger = await tester.startGesture(
        tester.getCenter(find.byKey(_box)),
        kind: PointerDeviceKind.touch,
      );
      await tester.pumpAndSettle();
      expect(_translateY(_pose(tester)), 0);
      await finger.up();
    });
  });

  group('press feedback', () {
    testWidgets('the box gives under a press and springs back',
        (WidgetTester tester) async {
      int taps = 0;
      await tester.pumpWidget(_page(_card(
        const DVModifier().pressScale().onTap(() => taps++).tooltip('Book lashes'),
      )));

      final TestGesture finger = await tester.startGesture(
        tester.getCenter(find.byKey(_box)),
        kind: PointerDeviceKind.touch,
      );
      await tester.pumpAndSettle();
      expect(_pose(tester).storage[0], closeTo(0.98, 0.001), reason: 'x scale');
      expect(_pose(tester).storage[5], closeTo(0.98, 0.001), reason: 'y scale');

      await finger.up();
      await tester.pumpAndSettle();
      expect(_isIdentity(_pose(tester)), isTrue);
      expect(taps, 1, reason: 'the press feedback must not swallow the tap');
    });
  });

  group('tilt and parallax', () {
    testWidgets('the box turns toward the mouse', (WidgetTester tester) async {
      await tester.pumpWidget(_page(_card(const DVModifier().tilt())));
      final Rect rect = tester.getRect(find.byKey(_box));

      await _mouseAt(tester, rect.topRight + const Offset(-2, 2));
      expect(_isIdentity(_pose(tester)), isFalse,
          reason: 'a mouse near a corner tilts the box');
    });

    testWidgets('a parallax layer inside follows the pointer further',
        (WidgetTester tester) async {
      await tester.pumpWidget(_page(KeyedSubtree(
        key: _box,
        child: DVBox(
          DVBox(const DVText('photo'), const DVModifier().parallax(12)),
          const DVModifier().tilt().width(200).height(120),
        ),
      )));
      final Rect rect = tester.getRect(find.byKey(_box));
      await _mouseAt(tester, rect.centerRight - const Offset(2, 0));

      final Transform shift = tester.widget<Transform>(
        find.byKey(const ValueKey<String>('dv-parallax')),
      );
      expect(shift.transform.getTranslation().x, greaterThan(6),
          reason: 'at the right edge the layer drifts right, up to 12 px');
    });

    testWidgets('a touch never tilts it', (WidgetTester tester) async {
      await tester.pumpWidget(_page(_card(const DVModifier().tilt())));
      final Rect rect = tester.getRect(find.byKey(_box));
      final TestGesture finger = await tester.startGesture(
        rect.topLeft + const Offset(2, 2),
        kind: PointerDeviceKind.touch,
      );
      await finger.moveTo(rect.bottomRight - const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(_isIdentity(_pose(tester)), isTrue);
      await finger.up();
    });
  });

  group('reduced motion turns it all off', () {
    testWidgets('the system setting', (WidgetTester tester) async {
      await tester.pumpWidget(_page(
        _card(const DVModifier().interactive().tilt().onTap(() {}).tooltip('Open')),
        reduced: true,
      ));
      final Rect rect = tester.getRect(find.byKey(_box));
      final TestGesture mouse = await _mouseAt(tester, rect.topRight + const Offset(-2, 2));
      expect(_isIdentity(_pose(tester)), isTrue);

      await mouse.down(rect.topRight + const Offset(-2, 2));
      await tester.pumpAndSettle();
      expect(_isIdentity(_pose(tester)), isTrue);
      await mouse.up();
    });

    testWidgets('DVMotion(enabled: false) for the app', (WidgetTester tester) async {
      DVMotion.app = const DVMotion(enabled: false);
      await tester.pumpWidget(_page(_card(const DVModifier().liftOnHover().tilt())));
      await _mouseAt(tester, tester.getCenter(find.byKey(_box)) + const Offset(60, 30));
      expect(_isIdentity(_pose(tester)), isTrue);
    });

    testWidgets('.motion(...) for one page or section', (WidgetTester tester) async {
      await tester.pumpWidget(_page(DVBox(
        _card(const DVModifier().liftOnHover()),
        const DVModifier().motion(const DVMotion(enabled: false)),
      )));
      await _mouseAt(tester, tester.getCenter(find.byKey(_box)));
      expect(_isIdentity(_pose(tester)), isTrue);
    });

    testWidgets('a reveal in a .motion(enabled: false) section is simply there',
        (WidgetTester tester) async {
      await tester.pumpWidget(_page(DVBox(
        DVBox(const DVText('section'), const DVModifier().revealOnScroll()),
        const DVModifier().motion(const DVMotion(enabled: false)),
      )));
      expect(find.byType(AnimatedOpacity), findsNothing);
    });
  });

  group('the control a keyboard and a reader meet is unchanged', () {
    testWidgets('same semantics with and without motion',
        (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      // ignore: deprecated_member_use
      String tree(WidgetTester tester) => tester.binding.pipelineOwner
          .semanticsOwner!.rootSemanticsNode!
          .toStringDeep(childOrder: DebugSemanticsDumpOrder.traversalOrder)
          // Node ids differ between two pumps; the content must not.
          .replaceAll(RegExp(r'#[0-9a-f]+'), '#');

      DVModifier control(DVModifier base) =>
          base.onTap(() {}).tooltip('Book a manicure').rounded(12);

      await tester.pumpWidget(_page(_card(control(const DVModifier()))));
      final String plain = tree(tester);

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_page(_card(control(
        const DVModifier().interactive().tilt().depth(2).focusRing(const Color(0xFF13235B)),
      ))));
      expect(tree(tester), plain);
      handle.dispose();
    });

    testWidgets('the tooltip still shows on hover', (WidgetTester tester) async {
      await tester.pumpWidget(_page(_card(
        const DVModifier().interactive().tilt().onTap(() {}).tooltip('Book a manicure'),
      )));
      await _mouseAt(tester, tester.getCenter(find.byKey(_box)));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Book a manicure'), findsWidgets);
    });

    testWidgets('the focus ring takes the colour asked for',
        (WidgetTester tester) async {
      DVMotion.app = const DVMotion(focusRingColor: Color(0xFF2B4FBF));
      await tester.pumpWidget(_page(_card(
        const DVModifier().onTap(() {}).tooltip('Book'),
      )));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();

      final Container ring = tester.widget<Container>(
        find.byKey(const ValueKey<String>('dv-control:Book')),
      );
      final BoxDecoration decoration = ring.foregroundDecoration! as BoxDecoration;
      expect((decoration.border! as Border).top.color, const Color(0xFF2B4FBF));
    });
  });

  group('depth', () {
    testWidgets('each level is a deeper soft shadow, and 0 is none',
        (WidgetTester tester) async {
      List<BoxShadow> shadowsAt(int level) =>
          const DVModifier().depth(level).shadows ?? const <BoxShadow>[];
      expect(shadowsAt(0), isEmpty);
      double reach(int level) => shadowsAt(level)
          .fold<double>(0, (double most, BoxShadow s) => s.blurRadius > most ? s.blurRadius : most);
      expect(reach(1), lessThan(reach(2)));
      expect(reach(2), lessThan(reach(4)));
    });
  });

  group('reveal on scroll', () {
    testWidgets('content already on the first screen is never hidden',
        (WidgetTester tester) async {
      // SSR-first: the server document is on screen when Flutter takes over.
      // A section that dropped to opacity 0 and faded back in would flash the
      // very content the reader is already looking at.
      await tester.pumpWidget(_page(
        DVBox(const DVText('hero'), const DVModifier().revealOnScroll()),
      ));
      await tester.pump();
      for (final AnimatedOpacity fade
          in tester.widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))) {
        expect(fade.opacity, 1.0, reason: 'the first screen stays visible');
        expect(fade.duration, Duration.zero,
            reason: 'and it does not animate in after takeover');
      }
    });

    testWidgets('order staggers by the app step', (WidgetTester tester) async {
      DVMotion.app = const DVMotion(revealStep: Duration(milliseconds: 100));
      expect(
        const DVModifier().revealOnScroll(order: 3).revealOrder,
        3,
      );
    });
  });

  group('page transitions', () {
    testWidgets('reduced motion shows the next page without a transition',
        (WidgetTester tester) async {
      final CustomTransitionPage<void> page = dvTransitionPage<void>(
        child: const Text('next'),
        spec: const PageTransitionSpec(type: DvTransition.slideUp),
      );
      late Widget built;
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(builder: (BuildContext context) {
            built = page.transitionsBuilder(
              context,
              const AlwaysStoppedAnimation<double>(0.5),
              const AlwaysStoppedAnimation<double>(0),
              const Text('next'),
            );
            return const SizedBox();
          }),
        ),
      ));
      expect(built, isA<Text>());
    });
  });
}
