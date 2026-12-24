// A page that does not scroll by itself, in a layout that gives it an
// Expanded over a bottom bar, did not scroll at all and had no "To the bottom"
// button: its rows were cut off at the bar (found fixing the button's place,
// PR #516). The shell steps aside for a layout that fills the screen, and the
// page inside it was left with nothing to scroll it. Every page scrolls when
// it is taller than its space, whatever the layout, with nothing in the app.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/widgets/page_viewport.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/tooltip_finder.dart';

/// A phone: 390 x 844 points with a 34-point home indicator.
void phone(WidgetTester tester) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
  tester.view.viewPadding = const FakeViewPadding(bottom: 34 * 3);
  addTearDown(tester.view.reset);
}

/// The page area Expanded over a bottom bar.
class _BarLayout extends DartvelLayout {
  const _BarLayout({required super.child});
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(child: child),
          NavigationBar(
            destinations: const <Widget>[
              NavigationDestination(icon: Icon(Icons.pin), label: 'Codes'),
              NavigationDestination(icon: Icon(Icons.add), label: 'Add'),
              NavigationDestination(icon: Icon(Icons.tune), label: 'Settings'),
            ],
          ),
        ],
      );
}

/// A header above the page, with no Expanded: the shell scrolls it all.
class _HeaderLayout extends DartvelLayout {
  const _HeaderLayout({required super.child});
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[const SizedBox(height: 60, child: Text('Site header')), child],
      );
}

/// A plain tall Column: no scroll view of its own.
Widget tallColumn() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[for (int row = 0; row < 60; row++) SizedBox(height: 50, child: Text('Row $row'))],
    );

/// As the generated router composes a route: the page shell, the layouts,
/// and the page in its body.
Widget routed(Widget Function(Widget page) layout) => MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Codes'),
        child: layout(DVPageBody(child: tallColumn())),
      ),
    );

Iterable<RenderDVPageViewport> viewports(WidgetTester tester) =>
    tester.renderObjectList<RenderDVPageViewport>(find.byWidgetPredicate(
      (Widget widget) => widget.runtimeType.toString() == '_DVPageViewportBox',
    ));

void main() {
  setUp(DVPageScrollMemory.reset);
  tearDown(DVPageScrollMemory.reset);

  testWidgets('a plain tall page above a bottom bar scrolls, with the jump button above the bar',
      (WidgetTester tester) async {
    phone(tester);
    await tester.pumpWidget(routed((Widget page) => _BarLayout(child: page)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'the page overflowed the space above the bar');

    final Rect bar = tester.getRect(find.byType(NavigationBar));
    final Finder jump = find.byKey(const ValueKey<String>('dv-page-scroll'));
    expect(jump, findsOneWidget, reason: 'a page taller than its space gets the button');
    expect(find.dvTooltip('To the bottom'), findsOneWidget);
    expect(find.bySemanticsLabel('To the bottom'), findsOneWidget);
    final Rect button = tester.getRect(jump);
    expect(button.overlaps(bar), isFalse);
    expect(button.bottom, closeTo(bar.top - 20, 1));

    await tester.tap(find.dvTooltip('To the bottom'));
    await tester.pumpAndSettle();
    final Rect last = tester.getRect(find.text('Row 59'));
    expect(last.bottom, lessThanOrEqualTo(bar.top + 0.5), reason: 'the last row is reachable above the bar');
    expect(find.dvTooltip('Back to top'), findsOneWidget);

    // Dragging scrolls it too, back up to the first row.
    await tester.fling(find.text('Row 55'), const Offset(0, 3000), 3000);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Row 0')).top, closeTo(0, 1));
  });

  testWidgets('the keyboard scrolls it: End reaches the last row', (WidgetTester tester) async {
    phone(tester);
    await tester.pumpWidget(routed((Widget page) => _BarLayout(child: page)));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Row 59')).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(NavigationBar)).top + 0.5));
  });

  testWidgets('a screen reader sees one scroll container, the one that scrolls', (WidgetTester tester) async {
    phone(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(routed((Widget page) => _BarLayout(child: page)));
    await tester.pumpAndSettle();
    final Iterable<RenderDVPageViewport> all = viewports(tester);
    expect(all.where((RenderDVPageViewport viewport) => viewport.scrolls), hasLength(1));
    int scrollContainers = 0;
    void visit(SemanticsNode node) {
      if (node.getSemanticsData().hasAction(SemanticsAction.scrollUp) ||
          node.getSemanticsData().hasAction(SemanticsAction.scrollDown)) {
        scrollContainers++;
      }
      node.visitChildren((SemanticsNode child) {
        visit(child);
        return true;
      });
    }

    visit(tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
    expect(scrollContainers, 1);
    semantics.dispose();
  });

  testWidgets('a layout that does not fill the screen is still scrolled by the shell, as before',
      (WidgetTester tester) async {
    phone(tester);
    await tester.pumpWidget(routed((Widget page) => _HeaderLayout(child: page)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final List<RenderDVPageViewport> all = viewports(tester).toList();
    // The outermost one is the shell's: it scrolls, the page's steps aside.
    expect(all.first.scrolls, isTrue, reason: 'the shell scrolls the header and the page together');
    expect(all.skip(1).where((RenderDVPageViewport viewport) => viewport.scrolls), isEmpty);
    await tester.tap(find.dvTooltip('To the bottom'));
    await tester.pumpAndSettle();
    expect(find.text('Site header').hitTestable(), findsNothing, reason: 'the header scrolled away with the page');
  });

  testWidgets('a page with its own scroll view in that layout is not scrolled twice', (WidgetTester tester) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Codes'),
        child: _BarLayout(child: DVPageBody(child: SingleChildScrollView(child: tallColumn()))),
      ),
    ));
    await tester.pumpAndSettle();
    expect(viewports(tester).where((RenderDVPageViewport viewport) => viewport.scrolls), isEmpty);
    expect(find.byKey(const ValueKey<String>('dv-page-scroll')), findsOneWidget);
  });

  testWidgets('with @DVPage(scroll: false) the page is left alone', (WidgetTester tester) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Codes', scroll: false),
        child: _BarLayout(child: DVPageBody(child: SingleChildScrollView(child: tallColumn()))),
      ),
    ));
    await tester.pumpAndSettle();
    expect(viewports(tester), isEmpty);
  });
}
