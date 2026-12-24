// The "To the bottom / Back to top" button sat at a fixed 20 points from the
// bottom right of the window, so on a phone it covered the last tab of the
// app's bottom navigation, and on a phone with a home indicator it sat in the
// gesture area (owner, 23 Dec 2026: "almost every Dartvel app"). It belongs to
// the page's scroll view, so it sits at that view's bottom right: above a
// bottom navigation bar and above the safe area.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/widgets/page_viewport.dart';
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

/// A long page with three tabs at the bottom, as most Dartvel apps have.
Widget tabbedPage({bool material3Bar = true}) => Scaffold(
      body: ListView(
        children: <Widget>[for (int row = 0; row < 60; row++) SizedBox(height: 50, child: Text('Row $row'))],
      ),
      bottomNavigationBar: material3Bar
          ? NavigationBar(
              destinations: const <Widget>[
                NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
                NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
                NavigationDestination(icon: Icon(Icons.person), label: 'Profile'),
              ],
            )
          : BottomNavigationBar(
              items: const <BottomNavigationBarItem>[
                BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
                BottomNavigationBarItem(icon: Icon(Icons.search), label: 'Search'),
                BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
              ],
            ),
    );

/// The shape Dartvel Authenticator's vault layout has: the page above, a
/// NavigationBar under it, and the layout's button on (layouts have it unless
/// they say no).
class _TabsLayout extends DartvelLayout {
  const _TabsLayout({required super.child});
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

Widget longColumn() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[for (int row = 0; row < 60; row++) SizedBox(height: 50, child: Text('Row $row'))],
    );

Rect button(WidgetTester tester) => tester.getRect(find.byKey(const ValueKey<String>('dv-page-scroll')));

void expectClearOfBar(WidgetTester tester, Type bar) {
  final Rect jump = button(tester);
  final Rect tabs = tester.getRect(find.byType(bar));
  expect(jump.overlaps(tabs), isFalse, reason: 'button $jump covers the bottom navigation $tabs');
  expect(jump.bottom, closeTo(tabs.top - 20, 1), reason: 'it sits 20 points above the bar, not floating higher');
  expect(jump.right, lessThanOrEqualTo(390 - 8));
  // Still a named button with its tooltip.
  expect(find.dvTooltip('To the bottom'), findsOneWidget);
  expect(find.bySemanticsLabel('To the bottom'), findsOneWidget);
}

void main() {
  setUp(DVPageScrollMemory.reset);
  tearDown(DVPageScrollMemory.reset);

  testWidgets('in a page shell, at 390, it stays above the bottom navigation', (WidgetTester tester) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(
      home: DVPageShell(spec: const DVPageScaffoldSpec(title: 'Tabs'), child: DVPageScrollFrame(child: tabbedPage())),
    ));
    await tester.pumpAndSettle();
    expectClearOfBar(tester, NavigationBar);
  });

  testWidgets('with no page shell, at 390, it stays above the bottom navigation', (WidgetTester tester) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(home: DVPageScrollFrame(child: tabbedPage())));
    await tester.pumpAndSettle();
    expectClearOfBar(tester, NavigationBar);
  });

  testWidgets('a layout with a NavigationBar under its pages, as the Authenticator has', (WidgetTester tester) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(
      // As the generated router composes it: the page shell, the layout, the page.
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Codes'),
        child: _TabsLayout(child: SingleChildScrollView(child: longColumn())),
      ),
    ));
    await tester.pumpAndSettle();
    expectClearOfBar(tester, NavigationBar);
  });

  testWidgets('a Material 2 BottomNavigationBar too', (WidgetTester tester) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(home: DVPageScrollFrame(child: tabbedPage(material3Bar: false))));
    await tester.pumpAndSettle();
    expectClearOfBar(tester, BottomNavigationBar);
  });

  testWidgets('with no bottom navigation it stays above the home indicator', (WidgetTester tester) async {
    phone(tester);
    final Widget page = Scaffold(
      body: ListView(children: <Widget>[for (int row = 0; row < 60; row++) SizedBox(height: 50, child: Text('Row $row'))]),
    );
    await tester.pumpWidget(MaterialApp(
      home: DVPageShell(spec: const DVPageScaffoldSpec(title: 'Plain'), child: DVPageScrollFrame(child: page)),
    ));
    await tester.pumpAndSettle();
    expect(button(tester).bottom, lessThanOrEqualTo(844 - 34 - 8));
    await tester.pumpWidget(MaterialApp(home: DVPageScrollFrame(child: page)));
    await tester.pumpAndSettle();
    expect(button(tester).bottom, lessThanOrEqualTo(844 - 34 - 8));
  });

  testWidgets('on a desktop window with nothing below the page it keeps its corner', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 768);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: DVPageScrollFrame(
        child: ListView(children: <Widget>[for (int row = 0; row < 60; row++) SizedBox(height: 50, child: Text('Row $row'))]),
      ),
    ));
    await tester.pumpAndSettle();
    final Rect jump = button(tester);
    expect(jump.right, 1366 - 20);
    expect(jump.bottom, 768 - 20);
  });

  testWidgets('it follows the page back and forth: tapping still scrolls', (WidgetTester tester) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(home: DVPageScrollFrame(child: tabbedPage())));
    await tester.pumpAndSettle();
    await tester.tap(find.dvTooltip('To the bottom'));
    await tester.pumpAndSettle();
    expect(find.dvTooltip('Back to top'), findsOneWidget);
    expectClearOfBarTop(tester);
  });
}

void expectClearOfBarTop(WidgetTester tester) {
  expect(button(tester).overlaps(tester.getRect(find.byType(NavigationBar))), isFalse);
}
