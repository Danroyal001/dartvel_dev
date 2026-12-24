/// Debug-build explanations for layout mistakes made with Dartvel's own
/// primitives.
///
/// A release build draws these as a grey box and logs nothing, and a debug
/// build used to report them in Flutter's words -- "RenderFlex children have
/// non-zero flex but incoming height constraints are unbounded", "Incorrect
/// use of ParentDataWidget" -- which name widgets the application never
/// wrote. Found building the hotel twin (22 Dec 2026): a `DVBox.grid` inside
/// a `DVBox.row`, and `.fill()` in places with no room to fill. Each check
/// here names the Dartvel widget or modifier and says what to write instead.
///
/// Every check runs only under `assert`, so `dartvel dev` explains and a
/// release build pays nothing.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Reports [message] once per render object when the box is laid out with
/// no limit along an axis it needs one on, then lays out as before: the
/// framework's own error still follows, after ours has said which Dartvel
/// widget it is about.
class DVDebugLayoutBounds extends SingleChildRenderObjectWidget {
  const DVDebugLayoutBounds({
    super.key,
    required this.needsWidth,
    required this.needsHeight,
    required this.message,
    required super.child,
  });

  final bool needsWidth;
  final bool needsHeight;

  /// What to report, given whether the width (true) or the height (false)
  /// was the axis with no limit.
  final String Function(bool widthUnbounded) message;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderDebugLayoutBounds(needsWidth, needsHeight, message);

  @override
  void updateRenderObject(
      BuildContext context, _RenderDebugLayoutBounds renderObject) {
    renderObject
      ..needsWidth = needsWidth
      ..needsHeight = needsHeight
      ..message = message;
  }
}

class _RenderDebugLayoutBounds extends RenderProxyBox {
  _RenderDebugLayoutBounds(this.needsWidth, this.needsHeight, this.message);

  bool needsWidth;
  bool needsHeight;
  String Function(bool widthUnbounded) message;
  bool _reported = false;

  @override
  void performLayout() {
    final bool wide = needsWidth && !constraints.hasBoundedWidth;
    final bool tall = needsHeight && !constraints.hasBoundedHeight;
    if ((wide || tall) && !_reported) {
      _reported = true;
      FlutterError.reportError(FlutterErrorDetails(
        exception: FlutterError(message(wide)),
        library: 'dartvel',
        context: ErrorDescription('while laying out a Dartvel box'),
      ));
    }
    super.performLayout();
  }
}

/// Throws in a debug build when a box with `fill()`, described as [what],
/// is about to be placed somewhere an Expanded cannot go: anywhere but the
/// direct child of a list or a row.
///
/// [context] is the box's own; the Expanded the box returns applies to the
/// nearest render object above it, which is what this looks for. Returns
/// true so it can sit in an `assert`.
bool dvDebugCheckFillParent(BuildContext context, String what) {
  String? problem;
  context.visitAncestorElements((Element ancestor) {
    final Widget widget = ancestor.widget;
    if (widget is ParentDataWidget) {
      if (widget is Flexible) {
        problem = 'it is inside something that already takes a share of its '
            'own list or row (a DVBox.grid cell, or a box with fill() around '
            'it), and only one of the two can';
        return false;
      }
      return true;
    }
    if (ancestor is RenderObjectElement) {
      if (ancestor.renderObject is! RenderFlex) {
        problem = 'it is inside ${_describe(widget)}';
      }
      return false;
    }
    return true;
  });
  final String? found = problem;
  if (found == null) return true;
  throw FlutterError.fromParts(<DiagnosticsNode>[
    ErrorSummary('DVModifier.fill() on $what is not the direct child of a '
        'DVBox.list or DVBox.row.'),
    ErrorDescription('fill() takes the room the other children of a list or '
        'a row leave, so it must be a direct child of a DVBox.list or '
        'DVBox.row; here $found.'),
    ErrorHint('Remove fill(), or move it onto the child of the list or row '
        'whose room it should take. A release build draws this as a grey '
        'box with no message.'),
  ]);
}

String _describe(Widget widget) {
  final String name = widget.runtimeType.toString();
  return switch (name) {
    'Align' || 'Center' => 'an align() or centered() box',
    'OverflowBar' => 'a DVBox.row that stacks its children when narrow',
    _ => 'a $name, not a list or a row',
  };
}
