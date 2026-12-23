/// What the build's capture reads from the running application so the
/// server-rendered document looks like the page Flutter draws: the theme,
/// and how each paragraph and box on the page is painted.
///
/// The capture (`semantics_capture.dart` in dartvel_cli) loads every route
/// in a browser. It already reads the semantics tree, which says what the
/// page is; this says what it looks like, which semantics does not carry --
/// colours, the typeface, the type scale, a code block's dark background, a
/// filled button. All of it is read, nothing guessed: the theme from
/// `Theme.of`, and each paragraph's style from the [RenderParagraph] that
/// paints it.
///
/// Only on the capture's request (`globalThis.__dartvelCapture`), so a page a
/// reader loads pays nothing for it. Nothing here needs a browser.
library;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../find/find_in_page.dart';

/// [color] as `#rrggbb`, or `#rrggbbaa` when it is not opaque.
String dvCssHex(Color color) {
  String two(double channel) =>
      (channel * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  final String rgb = '#${two(color.r)}${two(color.g)}${two(color.b)}';
  return color.a >= 1 ? rgb : '$rgb${two(color.a)}';
}

Map<String, Object?> _style(TextStyle? style) => <String, Object?>{
      if (style?.fontSize != null) 'size': style!.fontSize,
      if (style?.height != null) 'height': style!.height,
      if (style?.fontWeight != null) 'weight': style!.fontWeight!.value,
      if (style?.letterSpacing != null) 'letterSpacing': style!.letterSpacing,
    };

/// The theme at [context], as `DVDocumentTheme.fromJson` in dartvel_core
/// reads it.
Map<String, Object?> dvCaptureTheme(BuildContext context) {
  final ThemeData theme = Theme.of(context);
  final ColorScheme scheme = theme.colorScheme;
  final TextTheme text = theme.textTheme;
  // What a Text with no style is drawn in: the application's own default,
  // which is what most of a page's words are.
  final TextStyle body = DefaultTextStyle.of(context).style.merge(text.bodyMedium);
  return <String, Object?>{
    'brightness': theme.brightness.name,
    'background': dvCssHex(theme.scaffoldBackgroundColor),
    'surface': dvCssHex(scheme.surface),
    'text': dvCssHex(body.color ?? scheme.onSurface),
    'muted': dvCssHex(scheme.onSurfaceVariant),
    'primary': dvCssHex(scheme.primary),
    'onPrimary': dvCssHex(scheme.onPrimary),
    'outline': dvCssHex(scheme.outline),
    'container': dvCssHex(scheme.surfaceContainerHighest),
    if (body.fontFamily != null) 'fontFamily': body.fontFamily,
    'body': _style(body),
    'headings': <Object?>[
      for (final TextStyle? heading in <TextStyle?>[
        text.headlineLarge,
        text.headlineMedium,
        text.headlineSmall,
        text.titleLarge,
        text.titleMedium,
        text.titleSmall,
      ])
        _style(heading),
    ],
    'button': <String, Object?>{
      ..._style(text.labelLarge),
      // Material 3's buttons are stadiums 40 high; Material 2's had 4px
      // corners.
      'radius': theme.useMaterial3 ? 20 : 4,
    },
    // How a text field is drawn: outlined, filled, or (Material's default) a
    // line under it.
    'field': _fieldBorder(theme),
    'fieldRadius': theme.inputDecorationTheme.border is OutlineInputBorder
        ? (theme.inputDecorationTheme.border! as OutlineInputBorder)
            .borderRadius
            .topLeft
            .x
        : 4,
  };
}

/// Where [box] is on the page, in logical pixels from its top-left corner,
/// as `[x, y, width, height]`, rounded.
List<int>? _rect(RenderBox box) {
  if (!box.hasSize || !box.attached) return null;
  final Offset origin = box.localToGlobal(Offset.zero);
  return <int>[
    origin.dx.round(),
    origin.dy.round(),
    box.size.width.round(),
    box.size.height.round(),
  ];
}

/// Every paragraph the application paints, in tree order, with its text,
/// where it is and how it is set: `{t, r, family, size, weight, color,
/// height, spacing}`.
///
/// From the application's root, not only the page's content: an app bar or
/// a layout's header is drawn by the same document, and is set the same way.
List<Map<String, Object?>> dvCaptureParagraphs(BuildContext root) {
  final List<Map<String, Object?>> out = <Map<String, Object?>>[];
  void visit(Element element) {
    if (out.length >= 2000) return;
    final Widget widget = element.widget;
    if (widget is Offstage && widget.offstage) return;
    if (element is RenderObjectElement) {
      final RenderObject render = element.renderObject;
      if (render is RenderParagraph) _paragraph(render, out);
    }
    element.visitChildElements(visit);
  }

  if (root is Element) {
    visit(root);
  } else {
    for (final DVFoundParagraph paragraph
        in DVFindInPage.paragraphs(evenIfNotFindable: true)) {
      final RenderObject? render = paragraph.context.findRenderObject();
      if (render is RenderParagraph) _paragraph(render, out);
    }
  }
  return out;
}

void _paragraph(RenderParagraph render, List<Map<String, Object?>> out) {
  final List<int>? rect = _rect(render);
  if (rect == null) return;
  final String text = render.text
      .toPlainText(includeSemanticsLabels: false, includePlaceholders: false)
      .trim();
  if (text.isEmpty) return;
  final InlineSpan span = render.text;
  TextStyle? style = span.style;
  // A span with no style of its own holds children that have one: the
  // first is how the paragraph starts, which is how it reads.
  if (style?.fontSize == null && span is TextSpan) {
    final List<InlineSpan>? children = span.children;
    if (children != null && children.isNotEmpty) {
      style = (style ?? const TextStyle()).merge(children.first.style);
    }
  }
  final Color? color = style?.color ?? style?.foreground?.color;
  out.add(<String, Object?>{
    't': text.length > 300 ? text.substring(0, 300) : text,
    'r': rect,
    if (style?.fontFamily != null) 'family': style!.fontFamily,
    if (style?.fontSize != null) 'size': style!.fontSize,
    if (style?.fontWeight != null) 'weight': style!.fontWeight!.value,
    if (color != null) 'color': dvCssHex(color),
    if (style?.height != null) 'height': style!.height,
    if (style?.letterSpacing != null && style!.letterSpacing != 0)
      'spacing': style.letterSpacing,
  });
}

/// Every filled box the page paints that is big enough to be a surface --
/// a code block, a card, a filled button, a header bar -- as
/// `{r, color, radius}`, in paint order.
List<Map<String, Object?>> dvCaptureBoxes(BuildContext root) {
  final List<Map<String, Object?>> out = <Map<String, Object?>>[];
  final RenderObject? start = root.findRenderObject();
  if (start == null) return out;
  void visit(RenderObject object) {
    if (out.length >= 600) return;
    Color? color;
    double? radius;
    if (object is RenderDecoratedBox) {
      final Decoration decoration = object.decoration;
      if (decoration is BoxDecoration) {
        color = decoration.color;
        final BorderRadiusGeometry? corners = decoration.borderRadius;
        if (corners is BorderRadius) radius = corners.topLeft.x;
      } else if (decoration is ShapeDecoration) {
        color = decoration.color;
      }
    } else if (object is RenderPhysicalModel) {
      color = object.color;
      radius = object.borderRadius?.topLeft.x;
    } else if (object is RenderPhysicalShape) {
      color = object.color;
      final CustomClipper<Path>? clipper = object.clipper;
      if (clipper is ShapeBorderClipper) {
        final ShapeBorder shape = clipper.shape;
        if (shape is RoundedRectangleBorder) {
          final BorderRadiusGeometry corners = shape.borderRadius;
          if (corners is BorderRadius) radius = corners.topLeft.x;
        } else if (shape is StadiumBorder) {
          radius = 999;
        }
      }
    }
    if (color != null && color.a > 0 && object is RenderBox) {
      final List<int>? rect = _rect(object);
      if (rect != null && rect[2] >= 24 && rect[3] >= 16) {
        out.add(<String, Object?>{
          'r': rect,
          'color': dvCssHex(color),
          if (radius != null && radius > 0) 'radius': radius,
        });
      }
    }
    object.visitChildren(visit);
  }

  visit(start);
  return out;
}

String _fieldBorder(ThemeData theme) {
  final InputDecorationThemeData decoration = theme.inputDecorationTheme;
  if (decoration.border is OutlineInputBorder) return 'outline';
  if (decoration.filled) return 'filled';
  return 'underline';
}
