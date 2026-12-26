import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/widgets.dart';

import '../project/project.dart';

/// The graph, read once per run of the TUI.
final Future<TuiGraph> tuiGraph = loadTuiGraph();

/// A titled list of lines.
Widget section(String title, List<String> lines) => DVBox.list([
      DVText(title).modifier(sectionTitle),
      for (final String line in lines) DVText(line),
    ]).modifier(const DVModifier().padding(4));

/// The heading line.
final DVModifier titleText = const DVModifier().fontWeight(.w700).padding(4);

/// A section's heading.
final DVModifier sectionTitle = const DVModifier().fontWeight(.w700);
