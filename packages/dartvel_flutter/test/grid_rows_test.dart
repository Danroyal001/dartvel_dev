// DVBox.grid rows grow to fit their content. Square cells clipped anything
// taller than it is wide: a launcher's icon with its label under it lost the
// label (found on Dev Launcher, 11 Nov 2026).
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Dev Launcher's tile: a 52 px icon, a gap and a label, padded by 6.
Widget _tile(String label) => DVBox.list([
      const SizedBox(width: 52, height: 52),
      DVText(label),
    ], spacing: 6, modifier: DVModifier().padding(6));

void main() {
  equalRows();
  testWidgets('a cell taller than it is wide shows all of its content', (WidgetTester tester) async {
    // A 360 px phone less the launcher's 20 px sides: 80 px a column.
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DVBox.grid([for (final String name in ['Phone', 'Camera', 'Chrome', 'Gmail', 'Maps', 'Files']) _tile(name)], columns: 4, spacing: 4, responsive: false),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    for (final String name in ['Phone', 'Chrome', 'Files']) {
      final Rect label = tester.getRect(find.text(name));
      final Rect cell = tester.getRect(find.ancestor(of: find.text(name), matching: find.byType(DVBox)).first);
      expect(label.bottom, lessThanOrEqualTo(cell.bottom + 0.5), reason: '$name is inside its cell');
    }
  });

  testWidgets('it still lays out the given number of columns, row by row', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DVBox.grid([for (int i = 0; i < 6; i++) DVText('Cell $i')], columns: 3, responsive: false)),
    ));
    expect(tester.getTopLeft(find.text('Cell 0')).dy, tester.getTopLeft(find.text('Cell 2')).dy);
    expect(tester.getTopLeft(find.text('Cell 3')).dy, greaterThan(tester.getTopLeft(find.text('Cell 0')).dy));
    expect(tester.getTopLeft(find.text('Cell 1')).dx, greaterThan(tester.getTopLeft(find.text('Cell 0')).dx));
  });
}

// Cards in a row of a grid that end at different heights look broken: a
// service card with a longer line stood taller than its neighbours (DorXtra,
// 5 Dec 2026). crossAlign: DVCrossAlign.stretch gives every cell of a row the
// height of the row's tallest cell, the way a CSS grid lays out its items.
Widget _card(String key, String text) => KeyedSubtree(
      key: ValueKey<String>(key),
      child: DVBox(DVText(text), DVModifier().padding(8).backgroundColor(const Color(0xFFEEEEEE))),
    );

Future<void> _pumpCards(WidgetTester tester, {DVCrossAlign? crossAlign}) async {
  await tester.binding.setSurfaceSize(const Size(600, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final List<Widget> cards = [
    _card('short', 'Nails'),
    _card('long', 'Lashes that open up your eyes, from soft and natural to full and dramatic, fitted to suit you.'),
    _card('mid', 'Massage to ease a long week.'),
    _card('next', 'Beads'),
  ];
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: crossAlign == null
            ? DVBox.grid(cards, columns: 3, spacing: 8, responsive: false)
            : DVBox.grid(cards, columns: 3, spacing: 8, responsive: false, crossAlign: crossAlign),
      ),
    ),
  ));
}

double _height(WidgetTester tester, String key) => tester.getSize(find.byKey(ValueKey<String>(key))).height;

void equalRows() {
  testWidgets('crossAlign: stretch gives every cell of a row the tallest cell\'s height', (WidgetTester tester) async {
    await _pumpCards(tester, crossAlign: DVCrossAlign.stretch);
    expect(tester.takeException(), isNull);
    final double tallest = _height(tester, 'long');
    expect(tallest, greaterThan(_height(tester, 'next')), reason: 'the long text wraps onto more lines');
    expect(_height(tester, 'short'), closeTo(tallest, 0.5));
    expect(_height(tester, 'mid'), closeTo(tallest, 0.5));
    // The next row is sized by its own cells, not by the first row.
    expect(_height(tester, 'next'), lessThan(tallest));
    expect(tester.getTopLeft(find.byKey(const ValueKey<String>('short'))).dy,
        tester.getTopLeft(find.byKey(const ValueKey<String>('long'))).dy);
  });

  testWidgets('without it a cell keeps its own height, as before', (WidgetTester tester) async {
    await _pumpCards(tester);
    expect(_height(tester, 'short'), lessThan(_height(tester, 'long')));
  });

  testWidgets('a stretched grid of many cells still lays out without errors', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: DVBox.grid([for (int i = 0; i < 40; i++) _card('c$i', i.isEven ? 'Cell $i' : 'Cell $i with a longer line that wraps')],
              columns: 2, responsive: false, crossAlign: DVCrossAlign.stretch),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(_height(tester, 'c0'), closeTo(_height(tester, 'c1'), 0.5));
  });
}
