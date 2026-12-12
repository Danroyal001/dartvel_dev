/// [DVDocument]s that need no native library: a .pptx read and drawn in Dart,
/// and a folder of pictures.
library;

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../documents.dart';
import 'pptx_model.dart';
import 'pptx_painter.dart';
import 'pptx_reader.dart';

/// A .pptx drawn by [paintSlide].
final class DVPptxDocument extends DVDocument {
  DVPptxDocument(this.path, this._deck);

  /// Reads [bytes] as a .pptx called [name].
  factory DVPptxDocument.fromBytes(String name, Uint8List bytes) => DVPptxDocument(name, PptxReader.read(name, bytes));

  @override
  final String path;
  final PptxDeck _deck;

  @override
  int get pageCount => _deck.slides.length;

  @override
  DVPresentationRenderer? get renderedBy => DVPresentationRenderer.native;

  /// Whether every slide is drawn in full.
  bool get isComplete => _deck.slides.every((PptxSlide slide) => slide.warnings.isEmpty);

  PptxSlide _slide(int index) {
    RangeError.checkValidIndex(index, _deck.slides, 'index', pageCount);
    return _deck.slides[index];
  }

  @override
  Future<ui.Size> pageSize(int index) async {
    _slide(index);
    return ui.Size(_deck.size.width / 12700, _deck.size.height / 12700);
  }

  @override
  Future<ui.Image> renderPage(int index, {required int width}) => paintSlide(_deck, _slide(index), width);

  @override
  Future<String> notes(int index) async => _slide(index).notes;

  @override
  Future<String> text(int index) async => _slide(index).text;

  @override
  Future<List<String>> warnings(int index) async => _slide(index).warnings;

  @override
  Future<void> close() async => _deck.dispose();
}

/// A deck of pictures, one to a page, in the order given.
final class DVPictureDocument extends DVDocument {
  DVPictureDocument(this.path, this._names, this._pictures);

  @override
  final String path;
  final List<String> _names;
  final List<Uint8List> _pictures;
  final Map<int, Future<ui.Image>> _decoded = <int, Future<ui.Image>>{};

  @override
  int get pageCount => _pictures.length;

  Future<ui.Image> _image(int index) {
    RangeError.checkValidIndex(index, _pictures, 'index', pageCount);
    return _decoded.putIfAbsent(index, () async {
      try {
        final ui.Codec codec = await ui.instantiateImageCodec(_pictures[index]);
        final ui.FrameInfo frame = await codec.getNextFrame();
        codec.dispose();
        return frame.image;
      } on Object {
        throw DVDocumentUnavailable(path, '"${_names[index]}" is not a picture that can be shown.');
      }
    });
  }

  @override
  Future<ui.Size> pageSize(int index) async {
    final ui.Image image = await _image(index);
    return ui.Size(image.width.toDouble(), image.height.toDouble());
  }

  @override
  Future<ui.Image> renderPage(int index, {required int width}) async {
    final ui.Image image = await _image(index);
    final int height = (width * image.height / image.width).round().clamp(1, 1 << 15);
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final ui.Canvas canvas = ui.Canvas(recorder);
    canvas.drawImageRect(
      image,
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    final ui.Picture picture = recorder.endRecording();
    final ui.Image drawn = await picture.toImage(width, height);
    picture.dispose();
    return drawn;
  }

  @override
  Future<String> text(int index) async {
    RangeError.checkValidIndex(index, _names, 'index', pageCount);
    final String name = _names[index];
    return name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name;
  }

  @override
  Future<void> close() async {
    for (final Future<ui.Image> image in _decoded.values) {
      unawaited(image.then((ui.Image decoded) => decoded.dispose(), onError: (Object _) {}));
    }
    _decoded.clear();
  }
}

/// Wraps a document drawn elsewhere (LibreOffice's PDF) and answers
/// notes, text and warnings from the deck read natively.
final class DVNotedDocument extends DVDocument {
  DVNotedDocument(this._drawn, this._read);

  final DVDocument _drawn;
  final DVPptxDocument _read;

  @override
  String get path => _drawn.path;
  @override
  int get pageCount => _drawn.pageCount;
  @override
  DVPresentationRenderer? get renderedBy => DVPresentationRenderer.libreOffice;
  @override
  Future<ui.Size> pageSize(int index) => _drawn.pageSize(index);
  @override
  Future<ui.Image> renderPage(int index, {required int width}) => _drawn.renderPage(index, width: width);
  @override
  Future<String> notes(int index) => _read.notes(index);
  @override
  Future<String> text(int index) => _read.text(index);
  @override
  Future<void> close() async {
    await _drawn.close();
    await _read.close();
  }
}
