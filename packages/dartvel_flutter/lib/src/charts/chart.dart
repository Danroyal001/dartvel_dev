/// Charts drawn from data: `DVBox.chart(DVChart.bars(...))`.
///
/// A chart is a picture of numbers, so it is also the numbers: every bar is
/// a semantics node named "label: value", the chart is named by its title,
/// and a reader using a screen reader or Ctrl+F gets the same figures a
/// sighted reader sees. Bars scale to the largest value; each carries its
/// value above and its label below. Colours come from the theme
/// (`colorScheme.primary`) unless the chart names one.
library;

import 'package:material_ui/material_ui.dart';

/// One bar: what it is and how much.
class DVChartPoint {
  const DVChartPoint(this.label, this.value);

  final String label;
  final num value;
}

/// What to draw.
class DVChart {
  /// Vertical bars, one per point, in order.
  const DVChart.bars({required this.title, required this.points, this.format, this.color, this.height = 220});

  /// Names the chart for a screen reader and in the server-rendered page.
  final String title;
  final List<DVChartPoint> points;

  /// How a value is written ("₦15,000"); plain numbers otherwise.
  final String Function(num value)? format;
  final Color? color;

  /// The height of the bars' area, in logical pixels.
  final double height;

  String written(num value) => format == null ? '$value' : format!(value);
}

class DVChartView extends StatelessWidget {
  const DVChartView(this.chart, {super.key});

  final DVChart chart;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color bar = chart.color ?? theme.colorScheme.primary;
    final TextStyle small = (theme.textTheme.bodySmall ?? const TextStyle()).copyWith(color: theme.colorScheme.onSurfaceVariant);
    if (chart.points.isEmpty) {
      return Semantics(label: chart.title, container: true, child: Padding(padding: const EdgeInsets.all(16), child: Text('Nothing to show yet.', style: small)));
    }
    final num largest = chart.points.map((DVChartPoint point) => point.value).fold<num>(0, (num top, num value) => value > top ? value : top);
    return Semantics(
      label: chart.title,
      container: true,
      explicitChildNodes: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          for (final DVChartPoint point in chart.points)
            Expanded(
              child: MergeSemantics(
                child: Semantics(
                  label: '${point.label}: ${chart.written(point.value)}',
                  excludeSemantics: true,
                  child: Tooltip(
                    message: '${point.label}: ${chart.written(point.value)}',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                        FittedBox(fit: BoxFit.scaleDown, child: Text(chart.written(point.value), style: small)),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: chart.height,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              key: const ValueKey<String>('dv-chart-bar'),
                              height: largest <= 0 ? 0 : chart.height * (point.value.clamp(0, largest) / largest),
                              decoration: BoxDecoration(color: bar, borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(fit: BoxFit.scaleDown, child: Text(point.label, style: small)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
