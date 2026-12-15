/// Draws a [PptxSlide] with `dart:ui`: backgrounds, preset shapes, pictures
/// and text, the same on every target.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, FontWeight, FontStyle, TextDecoration, TextDirection, TextLeadingDistribution;

import 'pptx_model.dart';

const double _emuPerPoint = 12700;

/// Slide [index] of [deck], [width] pixels wide (its height follows the
/// slide), on white.
Future<ui.Image> paintSlide(PptxDeck deck, PptxSlide slide, int width) async {
  final double scale = width / deck.size.width;
  final int height = math.max(1, (deck.size.height * scale).round());
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(recorder, ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
  canvas.drawRect(ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), ui.Paint()..color = const ui.Color(0xFFFFFFFF));

  final ui.Rect page = ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
  final PptxFill? background = slide.background;
  if (background != null) await _fillRect(canvas, deck, background, page);

  for (final PptxShape shape in slide.shapes) {
    await _shape(canvas, deck, shape, scale);
  }
  final ui.Picture picture = recorder.endRecording();
  final ui.Image image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}


Future<void> _fillRect(ui.Canvas canvas, PptxDeck deck, PptxFill fill, ui.Rect box, {ui.Path? clip}) async {
  switch (fill) {
    case PptxSolid(:final ui.Color color):
      final ui.Paint paint = ui.Paint()..color = color;
      clip == null ? canvas.drawRect(box, paint) : canvas.drawPath(clip, paint);
    case PptxGradient():
      final double radians = fill.angle * math.pi / 180;
      final ui.Offset centre = box.center;
      final double reach = (box.width * math.cos(radians).abs() + box.height * math.sin(radians).abs()) / 2;
      final ui.Offset direction = ui.Offset(math.cos(radians), math.sin(radians)) * reach;
      final ui.Paint paint = ui.Paint()
        ..shader = ui.Gradient.linear(centre - direction, centre + direction, fill.stops, fill.positions);
      clip == null ? canvas.drawRect(box, paint) : canvas.drawPath(clip, paint);
    case PptxPictureFill(:final String path):
      final ui.Image? image = await deck.image(path);
      if (image == null) return;
      canvas.save();
      if (clip != null) canvas.clipPath(clip);
      _stretch(canvas, image, box, null);
      canvas.restore();
  }
}

void _stretch(ui.Canvas canvas, ui.Image image, ui.Rect box, ui.Rect? crop) {
  final double width = image.width.toDouble();
  final double height = image.height.toDouble();
  final ui.Rect source = crop == null
      ? ui.Rect.fromLTWH(0, 0, width, height)
      : ui.Rect.fromLTRB(crop.left * width, crop.top * height, width - crop.right * width, height - crop.bottom * height);
  canvas.drawImageRect(image, source, box, ui.Paint()..filterQuality = ui.FilterQuality.medium);
}

ui.Path _outline(PptxShape shape, ui.Rect box) {
  final ui.Path path = ui.Path();
  switch (shape.geometry) {
    case 'ellipse':
      path.addOval(box);
    case 'roundRect':
      path.addRRect(ui.RRect.fromRectAndRadius(box, ui.Radius.circular(math.min(box.width, box.height) * shape.cornerRatio)));
    case 'triangle':
      path
        ..moveTo(box.center.dx, box.top)
        ..lineTo(box.right, box.bottom)
        ..lineTo(box.left, box.bottom)
        ..close();
    case 'diamond':
      path
        ..moveTo(box.center.dx, box.top)
        ..lineTo(box.right, box.center.dy)
        ..lineTo(box.center.dx, box.bottom)
        ..lineTo(box.left, box.center.dy)
        ..close();
    default:
      path.addRect(box);
  }
  return path;
}

Future<void> _shape(ui.Canvas canvas, PptxDeck deck, PptxShape shape, double scale) async {
  final ui.Rect box = ui.Rect.fromLTWH(shape.box.left * scale, shape.box.top * scale, shape.box.width * scale, shape.box.height * scale);
  canvas.save();
  final ui.Offset centre = box.center;
  if (shape.rotation != 0 || shape.flipH || shape.flipV) {
    canvas.translate(centre.dx, centre.dy);
    if (shape.rotation != 0) canvas.rotate(shape.rotation * math.pi / 180);
    canvas.scale(shape.flipH ? -1 : 1, shape.flipV ? -1 : 1);
    canvas.translate(-centre.dx, -centre.dy);
  }

  final ui.Path outline = _outline(shape, box);
  if (shape.picture != null) {
    final ui.Image? image = await deck.image(shape.picture!);
    if (image != null) {
      canvas.save();
      if (shape.geometry != 'rect') canvas.clipPath(outline);
      _stretch(canvas, image, box, shape.crop);
      canvas.restore();
    }
  } else if (shape.fill != null && !shape.isLine) {
    await _fillRect(canvas, deck, shape.fill!, box, clip: shape.geometry == 'rect' ? null : outline);
  }
  final PptxLine? line = shape.line;
  if (line != null) {
    final ui.Paint stroke = ui.Paint()
      ..color = line.color
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = math.max(1, line.width * scale);
    if (shape.isLine) {
      canvas.drawLine(box.topLeft, box.bottomRight, stroke);
    } else {
      canvas.drawPath(outline, stroke);
    }
  }
  canvas.restore();

  // Text is never mirrored; it turns with the shape.
  final PptxText? text = shape.text;
  if (text != null && text.paragraphs.any((PptxParagraph p) => p.runs.isNotEmpty)) {
    canvas.save();
    if (shape.rotation != 0) {
      canvas.translate(centre.dx, centre.dy);
      canvas.rotate(shape.rotation * math.pi / 180);
      canvas.translate(-centre.dx, -centre.dy);
    }
    _paintText(canvas, text, box, scale);
    canvas.restore();
  }
}

class _Laid {
  _Laid(this.painter, this.top, this.left, this.bullet, this.bulletLeft);
  final TextPainter painter;
  final double top;
  final double left;
  final TextPainter? bullet;
  final double bulletLeft;
}

({List<_Laid> lines, double height}) _layout(PptxText text, double factor, double innerWidth, double scale) {
  final List<_Laid> laid = <_Laid>[];
  double y = 0;
  final Map<int, int> counters = <int, int>{};
  final double pixelsPerPoint = scale * _emuPerPoint;
  bool first = true;
  for (final PptxParagraph paragraph in text.paragraphs) {
    final double spaceBefore = first ? 0 : paragraph.spaceBefore * pixelsPerPoint * factor;
    first = false;
    y += spaceBefore;
    final double marginLeft = paragraph.marginLeft * scale;
    final double available = math.max(1, innerWidth - marginLeft);
    final List<PptxRun> runs = paragraph.runs;
    final double sizePx = (runs.isEmpty ? paragraph.emptySize : runs.first.size) * pixelsPerPoint * factor;
    final TextPainter painter = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: paragraph.align,
      text: TextSpan(
        children: <TextSpan>[
          for (final PptxRun run in runs)
            TextSpan(
              text: run.text,
              style: TextStyle(
                fontSize: run.size * pixelsPerPoint * factor,
                fontWeight: run.bold ? FontWeight.w700 : FontWeight.w400,
                fontStyle: run.italic ? FontStyle.italic : FontStyle.normal,
                decoration: run.underline ? TextDecoration.underline : TextDecoration.none,
                color: run.color,
                fontFamily: run.font,
                height: paragraph.lineSpacing,
                leadingDistribution: TextLeadingDistribution.even,
              ),
            ),
        ],
        style: TextStyle(fontSize: sizePx, height: paragraph.lineSpacing),
      ),
    );
    if (text.wrap) {
      painter.layout(minWidth: available, maxWidth: available);
    } else {
      painter.layout();
    }
    TextPainter? bullet;
    double bulletLeft = 0;
    if (paragraph.bullet != null && runs.isNotEmpty) {
      String mark = paragraph.bullet!;
      if (paragraph.numbered) {
        final int number = (counters[paragraph.level] ?? 0) + 1;
        counters[paragraph.level] = number;
        mark = '$number.';
      } else {
        counters.remove(paragraph.level);
      }
      final PptxRun lead = runs.first;
      bullet = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(text: mark, style: TextStyle(fontSize: lead.size * pixelsPerPoint * factor, color: lead.color, fontFamily: lead.font)),
      )..layout();
      bulletLeft = math.max(0, marginLeft + paragraph.indent * scale);
    } else {
      counters.remove(paragraph.level);
    }
    laid.add(_Laid(painter, y, marginLeft, bullet, bulletLeft));
    y += painter.height + paragraph.spaceAfter * pixelsPerPoint * factor;
  }
  return (lines: laid, height: y);
}

void _paintText(ui.Canvas canvas, PptxText text, ui.Rect box, double scale) {
  final ui.Rect inner = ui.Rect.fromLTRB(
    box.left + text.insets.left * scale,
    box.top + text.insets.top * scale,
    box.right - text.insets.right * scale,
    box.bottom - text.insets.bottom * scale,
  );
  if (inner.width <= 0 || inner.height <= 0) return;

  // Text that does not fit is made smaller until it does, as a projector
  // slide should never spill off its box.
  double factor = text.fontScale;
  var laid = _layout(text, factor, inner.width, scale);
  for (int step = 0; step < 24 && laid.height > inner.height && factor > 0.12; step++) {
    factor *= 0.9;
    laid = _layout(text, factor, inner.width, scale);
  }

  final double offset = switch (text.anchor) {
    'ctr' => (inner.height - laid.height) / 2,
    'b' => inner.height - laid.height,
    _ => 0,
  };
  canvas.save();
  canvas.clipRect(box);
  for (final _Laid line in laid.lines) {
    final double dy = inner.top + math.max(0, offset) + line.top;
    line.painter.paint(canvas, ui.Offset(inner.left + line.left, dy));
    line.bullet?.paint(canvas, ui.Offset(inner.left + line.bulletLeft, dy));
  }
  canvas.restore();
  for (final _Laid line in laid.lines) {
    line.painter.dispose();
    line.bullet?.dispose();
  }
}
