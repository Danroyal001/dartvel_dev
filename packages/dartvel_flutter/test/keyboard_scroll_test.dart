// A page you cannot scroll from the keyboard.
//
// The arrow keys, Page Up, Page Down, Home, End and the space bar scroll a
// document in every browser and every document reader, and on a Dartvel page
// they did nothing: Flutter's scrollables answer a key only while they
// themselves hold focus, and on a freshly opened page nothing does. Found on
// dartvel.dev, where no key scrolled the home page at all.
//
// It is not a web question. A Bluetooth keyboard on Android, a presenter
// clicker paired to an iPhone -- which sends Page Up and Page Down -- and a
// TV remote all produce these keys, so the page has to answer them wherever
// a keyboard can reach it.
import 'dart:ui' show ViewFocusDirection, ViewFocusEvent, ViewFocusState;

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A page taller than the viewport, wrapped the way a generated page is.
Widget page({Axis axis = Axis.vertical, ScrollController? controller}) =>
    MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Long'),
        child: SingleChildScrollView(
          controller: controller,
          scrollDirection: axis,
          child: SizedBox(
            height: axis == Axis.vertical ? 4000 : 100,
            width: axis == Axis.horizontal ? 4000 : 100,
          ),
        ),
      ),
    );

void main() {
  focusReturnsTests();
  viewFocusTests();

  late ScrollController controller;

  setUp(() => controller = ScrollController());
  tearDown(() => controller.dispose());

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  testWidgets('the arrow keys scroll a page nobody has clicked on',
      (WidgetTester tester) async {
    await tester.pumpWidget(page(controller: controller));
    await tester.pumpAndSettle();

    await press(tester, LogicalKeyboardKey.arrowDown);

    expect(controller.offset, greaterThan(0));
  });

  testWidgets('Page Down moves about a screen, Page Up comes back',
      (WidgetTester tester) async {
    await tester.pumpWidget(page(controller: controller));
    await tester.pumpAndSettle();
    final double viewport = tester.getSize(find.byType(Scaffold)).height;

    await press(tester, LogicalKeyboardKey.pageDown);
    final double down = controller.offset;
    await press(tester, LogicalKeyboardKey.pageUp);

    // A screen less an overlap, which is what every reader does: a page turn
    // that shows no line twice loses the reader's place.
    expect(down, greaterThan(viewport * 0.5));
    expect(down, lessThanOrEqualTo(viewport));
    expect(controller.offset, 0);
  });

  testWidgets('Home and End go to the ends', (WidgetTester tester) async {
    await tester.pumpWidget(page(controller: controller));
    await tester.pumpAndSettle();

    await press(tester, LogicalKeyboardKey.end);
    expect(controller.offset, controller.position.maxScrollExtent);

    await press(tester, LogicalKeyboardKey.home);
    expect(controller.offset, 0);
  });

  testWidgets('a horizontal page answers the left and right arrows',
      (WidgetTester tester) async {
    await tester.pumpWidget(
        page(axis: .horizontal, controller: controller));
    await tester.pumpAndSettle();

    await press(tester, LogicalKeyboardKey.arrowRight);

    expect(controller.offset, greaterThan(0));
  });

  testWidgets('a text field keeps its own arrow keys',
      (WidgetTester tester) async {
    final TextEditingController text = TextEditingController(text: 'abc');
    addTearDown(text.dispose);
    await tester.pumpWidget(MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Form'),
        child: SingleChildScrollView(
          controller: controller,
          child: Column(
            children: <Widget>[
              TextField(controller: text),
              const SizedBox(height: 4000),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    await press(tester, LogicalKeyboardKey.arrowLeft);

    expect(controller.offset, 0,
        reason: 'the caret moved; the page must not have');
  });
}

// Scrolling comes back after focus goes somewhere that cannot use it.
//
// autofocus only applies the first time the page builds. A right-click, or a
// click on a paragraph, can leave nothing focused at all -- on the web the
// context menu takes focus out of the Flutter view and hands it back to
// nobody -- and from then on the page answered no key at all. The reader has
// to click a link to get scrolling back, which is not something anyone would
// guess.
void focusReturnsTests() {
  late ScrollController controller;

  setUp(() => controller = ScrollController());
  tearDown(() => controller.dispose());

  testWidgets('the arrows work again after focus is dropped',
      (WidgetTester tester) async {
    await tester.pumpWidget(page(controller: controller));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0), reason: 'scrolls to begin with');

    // What a right-click leaves behind: nothing holds focus.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    final double before = controller.offset;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    expect(controller.offset, greaterThan(before),
        reason: 'the page takes the keys back when nothing else wants them');
  });

  testWidgets('a field that takes focus still keeps its own keys',
      (WidgetTester tester) async {
    // The page must not snatch focus back from something a reader is using.
    final FocusNode field = FocusNode();
    addTearDown(field.dispose);
    await tester.pumpWidget(MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Long'),
        child: Column(children: <Widget>[
          TextField(focusNode: field),
          Expanded(
            child: SingleChildScrollView(
              controller: controller,
              child: const SizedBox(height: 4000),
            ),
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();

    field.requestFocus();
    await tester.pumpAndSettle();
    expect(field.hasPrimaryFocus, isTrue);

    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(field.hasPrimaryFocus, isTrue,
        reason: 'the page does not take focus off what the reader is typing in');
  });
}

// The page does not pull the browser's focus back into the app.
//
// sigmadev.digital's calculators on a phone (Dartvel 3.47.24, SSR-first):
// once Flutter had started, and until it took the page over -- six seconds
// and more on 3G -- a tap on a field of the server-rendered page typed
// nothing. The tap moved the browser's focus out of the Flutter view, the
// framework parked its focus on the root scope, this widget took it back,
// and the engine, asked to focus the view again, moved the browser's focus
// off the field the visitor had just tapped. The same pull took focus off a
// platform view (an embedded map, an iframe) and, on desktop, raised a
// window the person had just left. Focus that leaves the view is the
// person's; the page answers keys again when focus comes back.
void viewFocusTests() {
  testWidgets('focus that leaves the view stays where it went',
      (WidgetTester tester) async {
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    final int viewId = tester.view.viewId;

    // The browser's focus goes to an element outside the view (a field of
    // the server-rendered document); the engine reports the view unfocused.
    tester.platformDispatcher.resetFocusedViewTestValues();
    tester.binding.handleViewFocusChanged(ViewFocusEvent(
      viewId: viewId,
      state: ViewFocusState.unfocused,
      direction: ViewFocusDirection.undefined,
    ));
    await tester.pumpAndSettle();

    expect(
      tester.platformDispatcher.testFocusEvents
          .where((ViewFocusEvent event) => event.state == ViewFocusState.focused),
      isEmpty,
      reason: 'nothing asks the engine to take the focus back into the view',
    );
    expect(FocusManager.instance.primaryFocus, FocusManager.instance.rootScope,
        reason: 'focus stays parked while the view does not have it');
  });

  testWidgets('the keys come back when focus returns to the view',
      (WidgetTester tester) async {
    final ScrollController controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(page(controller: controller));
    await tester.pumpAndSettle();
    final int viewId = tester.view.viewId;

    tester.binding.handleViewFocusChanged(ViewFocusEvent(
      viewId: viewId,
      state: ViewFocusState.unfocused,
      direction: ViewFocusDirection.undefined,
    ));
    await tester.pumpAndSettle();
    tester.binding.handleViewFocusChanged(ViewFocusEvent(
      viewId: viewId,
      state: ViewFocusState.focused,
      direction: ViewFocusDirection.undefined,
    ));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0),
        reason: 'back in the view, the page takes the keys again');
  });
}
