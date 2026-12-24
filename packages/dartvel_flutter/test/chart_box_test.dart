// DVBox.chart: a bar chart drawn from data, readable by a screen reader as
// the same numbers (one label per bar), scaled so the largest bar fills it.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const DVChart chart = DVChart.bars(
    title: 'Money received by month',
    points: <DVChartPoint>[DVChartPoint('Oct', 30000), DVChartPoint('Nov', 60000), DVChartPoint('Dec', 15000)],
  );

  testWidgets('each bar is a labelled value, in order', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(width: 400, child: DVBox.chart(chart)))));
    expect(find.bySemanticsLabel('Money received by month'), findsOneWidget);
    expect(find.bySemanticsLabel('Oct: 30000'), findsOneWidget);
    expect(find.bySemanticsLabel('Nov: 60000'), findsOneWidget);
    expect(find.text('Dec'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('bars are scaled to the largest value', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(width: 400, child: DVBox.chart(chart)))));
    final List<double> heights = <double>[for (final Element bar in find.byKey(const ValueKey<String>('dv-chart-bar')).evaluate()) bar.size!.height];
    expect(heights, hasLength(3));
    expect(heights[1], greaterThan(heights[0]));
    expect(heights[0] / heights[1], closeTo(0.5, 0.01));
    expect(heights[2] / heights[1], closeTo(0.25, 0.01));
  });

  testWidgets('no points says so instead of an empty frame', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(width: 400, child: DVBox.chart(const DVChart.bars(title: 'Enrolments', points: <DVChartPoint>[]))))));
    expect(find.text('Nothing to show yet.'), findsOneWidget);
  });

  testWidgets('values are written with the chart\'s format', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(width: 400, child: DVBox.chart(DVChart.bars(title: 'Naira', points: const <DVChartPoint>[DVChartPoint('Nov', 1500000)], format: (num kobo) => '₦${kobo ~/ 100}'))))));
    expect(find.bySemanticsLabel('Nov: ₦15000'), findsOneWidget);
    expect(find.text('₦15000'), findsOneWidget);
    semantics.dispose();
  });
}
