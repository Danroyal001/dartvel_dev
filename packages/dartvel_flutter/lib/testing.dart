/// Widget-test helpers for Dartvel applications.
///
/// ```dart
/// import 'package:dartvel_flutter/testing.dart';
///
/// expect(find.dvTooltip('Save'), findsOneWidget);
/// ```
///
/// flutter_test 3.50's `find.byTooltip` imports `Tooltip` from
/// package:flutter/material.dart. material_ui's `Tooltip`, which Dartvel is
/// built on, is a different class (material_ui is a copy of the library, not
/// a re-export), so `find.byTooltip` never matches it directly. That matters
/// when the tooltip adds nothing to the semantics tree --
/// `excludeFromSemantics: true`, which is how every Dartvel control names
/// itself once, by its own label -- and then it finds nothing at all.
/// `find.dvTooltip` is flutter_test's rule read off material_ui's class, so it
/// finds everything `find.byTooltip` did as well. `dartvel upgrade --project`
/// moves an application's tests onto it.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// `find.dvTooltip`, for material_ui's Tooltip.
extension DVTooltipFinder on CommonFinders {
  /// The tooltip whose message is [message], as `find.byTooltip` finds it.
  Finder dvTooltip(Pattern message, {bool skipOffstage = true}) =>
      byWidgetPredicate((Widget widget) {
        bool matches(String? text) =>
            text != null &&
            (message is RegExp ? message.hasMatch(text) : text == message);
        if (widget is Tooltip) {
          final String text =
              widget.message ?? widget.richMessage?.toPlainText() ?? '';
          if ((widget.excludeFromSemantics ?? false) || text.isEmpty) {
            return matches(text);
          }
        }
        return widget is RawTooltip && matches(widget.semanticsTooltip);
      }, skipOffstage: skipOffstage);
}
