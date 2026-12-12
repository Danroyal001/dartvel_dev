/// What a .pptx holds, read into plain values the painter can draw: no XML and
/// no theme references are left in it. Every size is in EMU (914400 to the
/// inch, 12700 to the point), as the file has it.
library;

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// How a shape or the slide is filled.
sealed class PptxFill {
  const PptxFill();
}

final class PptxSolid extends PptxFill {
  const PptxSolid(this.color);
  final ui.Color color;
}

final class PptxGradient extends PptxFill {
  const PptxGradient(this.stops, this.positions, this.angle);
  final List<ui.Color> stops;
  final List<double> positions;

  /// Degrees clockwise from left-to-right.
  final double angle;
}

final class PptxPictureFill extends PptxFill {
  const PptxPictureFill(this.path);

  /// The picture's path inside the file.
  final String path;
}

/// An outline.
final class PptxLine {
  const PptxLine(this.color, this.width);
  final ui.Color color;

  /// EMU.
  final double width;
}

final class PptxRun {
  const PptxRun({
    required this.text,
    required this.size,
    required this.bold,
    required this.italic,
    required this.underline,
    required this.color,
    this.font,
  });

  final String text;

  /// Points.
  final double size;
  final bool bold;
  final bool italic;
  final bool underline;
  final ui.Color color;
  final String? font;
}

final class PptxParagraph {
  const PptxParagraph({
    required this.runs,
    required this.align,
    required this.marginLeft,
    required this.indent,
    required this.bullet,
    required this.numbered,
    required this.level,
    required this.spaceBefore,
    required this.spaceAfter,
    required this.lineSpacing,
    required this.emptySize,
  });

  final List<PptxRun> runs;
  final ui.TextAlign align;

  /// EMU.
  final double marginLeft;
  final double indent;

  /// The bullet character; null for none.
  final String? bullet;

  /// A numbered list: the number is counted at paint time.
  final bool numbered;
  final int level;

  /// Points.
  final double spaceBefore;
  final double spaceAfter;

  /// Times the font's natural line height; null is single.
  final double? lineSpacing;

  /// The size an empty paragraph takes, points.
  final double emptySize;

  String get text => runs.map((PptxRun run) => run.text).join();
}

final class PptxText {
  const PptxText({
    required this.paragraphs,
    required this.anchor,
    required this.insets,
    required this.wrap,
    required this.fontScale,
  });

  final List<PptxParagraph> paragraphs;

  /// `t`, `ctr` or `b`.
  final String anchor;

  /// Left, top, right, bottom, EMU.
  final ui.Rect insets;
  final bool wrap;

  /// 1.0, or what the file's autofit asked for.
  final double fontScale;
}

/// One thing on a slide, in slide coordinates.
final class PptxShape {
  const PptxShape({
    required this.box,
    this.rotation = 0,
    this.flipH = false,
    this.flipV = false,
    this.geometry = 'rect',
    this.cornerRatio = 0.16667,
    this.fill,
    this.line,
    this.text,
    this.picture,
    this.crop,
    this.isLine = false,
  });

  /// EMU.
  final ui.Rect box;

  /// Degrees clockwise.
  final double rotation;
  final bool flipH;
  final bool flipV;

  /// The preset geometry's name: `rect`, `roundRect`, `ellipse`, `triangle`,
  /// `diamond`, `line`.
  final String geometry;
  final double cornerRatio;
  final PptxFill? fill;
  final PptxLine? line;
  final PptxText? text;

  /// A picture's path inside the file.
  final String? picture;

  /// Left, top, right and bottom as fractions to cut off the picture.
  final ui.Rect? crop;
  final bool isLine;
}

final class PptxSlide {
  const PptxSlide({
    required this.background,
    required this.shapes,
    required this.notes,
    required this.text,
    required this.warnings,
  });

  final PptxFill? background;

  /// The layout's and master's own decorations first, then the slide's.
  final List<PptxShape> shapes;
  final String notes;

  /// What the slide says, a paragraph to a line.
  final String text;

  /// What the reader met and could not draw.
  final List<String> warnings;
}

final class PptxDeck {
  PptxDeck({required this.size, required this.slides, required this.media});

  /// EMU.
  final ui.Size size;
  final List<PptxSlide> slides;

  /// Every file in the package that is a picture, by path.
  final Map<String, Uint8List> media;

  final Map<String, Future<ui.Image?>> _decoded = <String, Future<ui.Image?>>{};

  /// The picture at [path], decoded once; null when it will not decode.
  Future<ui.Image?> image(String path) => _decoded.putIfAbsent(path, () async {
        final Uint8List? bytes = media[path];
        if (bytes == null) return null;
        try {
          final ui.Codec codec = await ui.instantiateImageCodec(bytes);
          final ui.FrameInfo frame = await codec.getNextFrame();
          codec.dispose();
          return frame.image;
        } on Object {
          return null;
        }
      });

  /// Frees the decoded pictures.
  void dispose() {
    for (final Future<ui.Image?> image in _decoded.values) {
      unawaited(image.then((ui.Image? decoded) => decoded?.dispose()));
    }
    _decoded.clear();
  }
}
