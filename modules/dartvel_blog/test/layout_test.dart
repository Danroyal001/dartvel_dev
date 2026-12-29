// The reading column every blog page sits in lays out without an error: a
// layout that throws at runtime leaves the build's capture of the page empty.
import 'package:dartvel_blog/src/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final double width in <double>[390, 1024, 1366]) {
    testWidgets('the reading column lays out at $width wide', (WidgetTester tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: Builder(builder: (BuildContext context) => blogColumn(context, const <Widget>[DVText('A post')]))),
      ));
      expect(tester.takeException(), isNull);
      expect(find.text('A post'), findsOneWidget);
      expect(tester.getSize(find.text('A post')).width, lessThanOrEqualTo(720));
    });
  }
}
