// The server-rendered page scrolled everything inside the page shell with the
// document, the parts the app keeps fixed included: dartvel.dev's header
// scrolled away before Flutter took over, and so would a bottom bar (found
// fixing PR #523). The app scrolls only the page between them. The paint
// snapshot the build reads must say so: the header and the bar are pinned,
// the rows scroll, and the region that scrolls is reported, so the server
// page can keep what is outside it fixed and end its scroll where the app's
// ends, above the bar.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/seo/paint_snapshot.dart';
import 'package:dartvel_flutter/src/widgets/page_viewport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

List<Map<String, Object?>> _items(Map<String, Object?> snapshot) =>
    (snapshot['items']! as List<Object?>).cast<Map<String, Object?>>();

Map<String, Object?> _text(Map<String, Object?> snapshot, String text) =>
    _items(snapshot).firstWhere(
        (Map<String, Object?> item) => item['k'] == 't' && item['text'] == text);

/// A header, the page area Expanded, a bottom bar: dartvel.dev's layout with
/// a bar under it.
class _ChromeLayout extends DartvelLayout {
  const _ChromeLayout({required super.child});
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const ColoredBox(
            color: Color(0xFF101010),
            child: SizedBox(height: 60, child: Text('Site header')),
          ),
          Expanded(child: child),
          const ColoredBox(
            color: Color(0xFF202020),
            child: SizedBox(height: 56, child: Text('Bottom bar')),
          ),
        ],
      );
}

/// A header above the page with no Expanded: the app scrolls it with the page.
class _ScrolledHeaderLayout extends DartvelLayout {
  const _ScrolledHeaderLayout({required super.child});
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[const SizedBox(height: 60, child: Text('Site header')), child],
      );
}

Widget _tallColumn() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int row = 0; row < 40; row++) SizedBox(height: 50, child: Text('Row $row')),
      ],
    );

/// As the generated router composes a route.
Widget _routed(Widget Function(Widget page) layout) => MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Home'),
        child: layout(DVPageBody(child: _tallColumn())),
      ),
    );

void main() {
  setUp(() {
    DVPageScrollMemory.reset();
    final TestWidgetsFlutterBinding binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
  });
  tearDown(() {
    DVPageScrollMemory.reset();
    TestWidgetsFlutterBinding.instance.platformDispatcher.views.first
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
  });

  testWidgets('a header and a bottom bar outside the page area are pinned; the page scrolls',
      (WidgetTester tester) async {
    await tester.pumpWidget(_routed((Widget page) => _ChromeLayout(child: page)));
    await tester.pumpAndSettle();
    final Map<String, Object?> snapshot = dvPaintSnapshot();

    expect(_text(snapshot, 'Site header')['s'], isFalse, reason: 'the app keeps its header fixed');
    expect(_text(snapshot, 'Bottom bar')['s'], isFalse, reason: 'the app keeps its bar fixed');
    final Map<String, Object?> headerBox = _items(snapshot).firstWhere(
        (Map<String, Object?> item) => item['k'] == 'b' && item['bg'] == '#101010');
    expect(headerBox['s'], isFalse);
    expect(_text(snapshot, 'Row 0')['s'], isTrue);
    expect(_text(snapshot, 'Row 30')['s'], isTrue, reason: 'below the fold is still the page');

    // The region the app scrolls: between the header and the bar.
    expect(snapshot['pg'], <double>[0, 60, 400, 684]);
  });

  testWidgets('a header the app scrolls with the page still scrolls', (WidgetTester tester) async {
    await tester.pumpWidget(_routed((Widget page) => _ScrolledHeaderLayout(child: page)));
    await tester.pumpAndSettle();
    final Map<String, Object?> snapshot = dvPaintSnapshot();
    expect(_text(snapshot, 'Site header')['s'], isTrue);
    expect(_text(snapshot, 'Row 30')['s'], isTrue);
    expect(snapshot['pg'], <double>[0, 0, 400, 800], reason: 'the shell scrolls the whole screen');
  });

  testWidgets('an app bar over a list in a Scaffold stays pinned, the list is the region',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: DVPageShell(
        spec: const DVPageScaffoldSpec(title: 'Home'),
        child: Scaffold(
          appBar: AppBar(title: const Text('Bar')),
          body: ListView(children: <Widget>[
            for (int row = 0; row < 30; row++) SizedBox(height: 100, child: Text('Item $row')),
          ]),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final Map<String, Object?> snapshot = dvPaintSnapshot();
    expect(_text(snapshot, 'Bar')['s'], isFalse);
    expect(_text(snapshot, 'Item 0')['s'], isTrue);
    expect(snapshot['pg'], <double>[0, 56, 400, 744]);
  });
}
