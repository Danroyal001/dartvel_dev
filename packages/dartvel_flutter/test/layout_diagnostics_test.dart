// Layout mistakes that a release build draws as a grey box with nothing in
// the console. Found building the hotel twin (22 Dec 2026): a `DVBox.grid`
// inside a `DVBox.row`, and `.fill()` chained after `.align()` on a DVText.
//
// Either the framework lays the thing out, or `dartvel dev` (a debug build)
// says which Dartvel widget or modifier is wrong and what to do instead --
// never Flutter's RenderFlex wording, which names nothing the application
// wrote.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/foundation.dart' show FlutterExceptionHandler;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget framed(Widget child) => MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(width: 400, height: 600, child: child),
      ),
    );

/// Pumps [widget] and returns every error the framework reported while
/// doing so, as text. Each one, not the "multiple exceptions" summary
/// `takeException` gives when there is more than one.
Future<String> pumpReporting(WidgetTester tester, Widget widget) async {
  final List<String> errors = <String>[];
  final FlutterExceptionHandler? previous = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) => errors.add(details.toString());
  try {
    await tester.pumpWidget(widget);
  } finally {
    FlutterError.onError = previous;
  }
  return errors.join('\n');
}

void main() {
  group('fill() on a DVText', () {
    testWidgets('after align(), in a row, takes the width the row leaves',
        (WidgetTester tester) async {
      final String error = await pumpReporting(tester, framed(DVBox.row(<Widget>[
        DVBox(const DVText('icon'), const DVModifier().width(100)),
        const DVText('Name').modifier(
            const DVModifier().align(Alignment.centerLeft).fill()),
      ], spacing: 0)));

      expect(error, isEmpty,
          reason: 'a filling text is a filling child like a filling box');
      final Finder filled = find.ancestor(
          of: find.text('Name'), matching: find.byType(Expanded));
      expect(tester.getSize(filled).width, 300);
    });

    testWidgets('after align(), in a list, takes the height the list leaves',
        (WidgetTester tester) async {
      final String error = await pumpReporting(tester, framed(DVBox.list(<Widget>[
        DVBox(const DVText('header'), const DVModifier().height(100)),
        const DVText('Body').modifier(
            const DVModifier().align(Alignment.topLeft).fill()),
      ], spacing: 0)));

      expect(error, isEmpty);
      final Finder filled = find.ancestor(
          of: find.text('Body'), matching: find.byType(Expanded));
      expect(tester.getSize(filled).height, 500);
    });
  });

  group('fill() where there is no room to fill', () {
    testWidgets('a list in a scrolling page names fill() and the list',
        (WidgetTester tester) async {
      final String error = await pumpReporting(tester, framed(SingleChildScrollView(
        child: DVBox.list(<Widget>[
          const DVText('header'),
          const DVText('Body').modifier(const DVModifier().fill()),
        ]),
      )));

      expect(error, contains('fill()'));
      expect(error, contains('DVBox.list'));
      expect(error, contains('no height limit'));
      expect(error, contains("DVText('Body')"),
          reason: 'the message has to point at the child that asked to fill');
    });

    testWidgets('a row in a horizontal scroll names fill() and the row',
        (WidgetTester tester) async {
      final String error = await pumpReporting(tester, framed(SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DVBox.row(<Widget>[
          const DVText('left'),
          DVBox(const DVText('rest'), const DVModifier().fill()),
        ], align: DVAlign.start),
      )));

      expect(error, contains('fill()'));
      expect(error, contains('DVBox.row'));
      expect(error, contains('no width limit'));
    });
  });

  group('fill() outside a list or a row', () {
    testWidgets('in a grid cell, which already shares the row, it says so',
        (WidgetTester tester) async {
      // The hotel till: each item a tappable box with fill() in a grid.
      final String error = await pumpReporting(tester, framed(DVBox.grid(<Widget>[
        for (int item = 1; item <= 4; item++)
          DVBox(DVText('Item $item'), const DVModifier().fill()),
      ], responsive: false)));

      expect(error, contains('fill()'));
      expect(error, contains('direct child of a DVBox.list or DVBox.row'));
    });
  });

  group('DVBox.grid needs a width', () {
    testWidgets('inside a DVBox.row it says so, by name',
        (WidgetTester tester) async {
      final String error = await pumpReporting(tester, framed(DVBox.row(<Widget>[
        const DVText('Rooms'),
        DVBox.grid(<Widget>[
          for (int room = 1; room <= 4; room++) DVText('Room $room'),
        ]),
      ], crossAlign: DVCrossAlign.start)));

      expect(error, contains('DVBox.grid'));
      expect(error, contains('no width limit'));
      expect(error, contains('fill()'),
          reason: 'the message should say how to give it one');
    });

    testWidgets('with fill() inside the same row it lays out',
        (WidgetTester tester) async {
      final String error = await pumpReporting(tester, framed(DVBox.row(<Widget>[
        const DVText('Rooms'),
        DVBox.grid(<Widget>[
          for (int room = 1; room <= 4; room++) DVText('Room $room'),
        ], modifier: const DVModifier().fill()),
      ], crossAlign: DVCrossAlign.start)));

      expect(error, isEmpty);
      expect(find.text('Room 4'), findsOneWidget);
    });

    testWidgets('in a bounded page it lays out as before',
        (WidgetTester tester) async {
      final String error = await pumpReporting(tester, framed(SingleChildScrollView(
        child: DVBox.grid(<Widget>[
          for (int room = 1; room <= 4; room++) DVText('Room $room'),
        ], responsive: false),
      )));

      expect(error, isEmpty);
      expect(tester.getSize(find.text('Room 1')).width, lessThan(200));
    });
  });
}
