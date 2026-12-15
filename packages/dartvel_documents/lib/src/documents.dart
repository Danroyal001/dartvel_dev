import 'dart:typed_data';
import 'dart:ui' as ui;

import 'documents_backend_web.dart' if (dart.library.ffi) 'documents_backend_ffi.dart' as backend;
import 'pptx/pptx_document.dart';

/// A document cannot be opened here, and why: a file that is not there, a
/// damaged PDF, a presentation with no converter on this machine, a target
/// PDFium has no build for, the web.
final class DVDocumentUnavailable implements Exception {
  const DVDocumentUnavailable(this.path, this.reason);

  final String path;
  final String reason;

  @override
  String toString() => 'DVDocumentUnavailable: $path: $reason';
}

/// Presentations and documents opened by converting them to PDF first.
const Set<String> dvConvertedExtensions = <String>{
  'pptx', 'ppt', 'pps', 'ppsx', 'odp', 'key', 'docx', 'doc', 'odt', 'rtf',
};

/// PowerPoint's own format, which Dartvel reads and draws itself.
const Set<String> dvNativePresentationExtensions = <String>{'pptx', 'ppsx'};

/// Pictures a folder of slides can hold.
const Set<String> dvSlidePictureExtensions = <String>{'png', 'jpg', 'jpeg', 'gif', 'bmp', 'webp'};

/// What draws a PowerPoint's slides.
enum DVPresentationRenderer {
  /// Dartvel reads the file and draws its text, shapes and pictures itself:
  /// no other program, on every target including the web.
  native,

  /// LibreOffice converts the deck to PDF and PDFium draws the pages: the
  /// most faithful, where LibreOffice is installed.
  libreOffice,

  /// [native] when every slide can be drawn in full, otherwise
  /// [libreOffice] where it is installed, otherwise [native] as far as it
  /// goes (the slide says what it left out through [DVDocument.warnings]).
  auto,
}

/// Opening and rendering documents: PDF through PDFium, bundled with the
/// app; PowerPoint decks read and drawn by Dartvel itself, or through
/// LibreOffice where it is installed; a folder of pictures as a deck. Compiles
/// on every target; where it cannot open a document it says why.
///
/// ```dart
/// final DVDocument deck = await DVDocuments.open('/church/sunday.pptx');
/// final ui.Image slide = await deck.renderPage(0, width: 1920);
/// final String notes = await deck.notes(0);
/// ```
final class DVDocuments {
  const DVDocuments._();

  /// Opens [path]: a PDF directly, a .pptx by [renderer], other presentations
  /// and office documents by converting them to PDF with LibreOffice, a
  /// folder as a deck of the pictures in it (natural file order). Throws
  /// [DVDocumentUnavailable] with the reason when it cannot.
  static Future<DVDocument> open(String path, {DVPresentationRenderer renderer = DVPresentationRenderer.auto}) =>
      backend.dvOpenDocument(path, renderer);

  /// Opens a .pptx already in memory, called [name]: the way a browser gets a
  /// file. Drawn natively; other kinds need [open] on a desktop or phone.
  static Future<DVDocument> openBytes(String name, Uint8List bytes) async {
    final String extension = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    if (!dvNativePresentationExtensions.contains(extension)) {
      throw DVDocumentUnavailable(name, 'Only a .pptx can be opened from memory; this kind of file needs to be opened by its path.');
    }
    return DVPptxDocument.fromBytes(name, bytes);
  }

  /// A deck of pictures, one to a page, in the order given. [names] are the
  /// file names, which a page answers with for [DVDocument.text].
  static DVDocument openPictures(String name, List<String> names, List<Uint8List> pictures) {
    if (pictures.isEmpty) throw DVDocumentUnavailable(name, 'There are no pictures in it.');
    return DVPictureDocument(name, names, pictures);
  }

  /// LibreOffice's command, from PATH or where its installers put it; null
  /// where there is none (and always on the web).
  static String? dvFindLibreOffice() => backend.dvFindLibreOffice();
}

/// An open document. Close it when done; its pages render on demand.
abstract class DVDocument {
  const DVDocument();

  /// The file opened (the presentation, not its converted copy).
  String get path;

  int get pageCount;

  /// Page [index]'s size in points (1/72 inch).
  Future<ui.Size> pageSize(int index);

  /// Page [index] drawn [width] pixels wide (its height follows the page),
  /// on white, annotations included.
  Future<ui.Image> renderPage(int index, {required int width});

  /// What draws a PowerPoint's pages; null for a document that is not one.
  DVPresentationRenderer? get renderedBy => null;

  /// Page [index]'s speaker notes, a paragraph to a line; empty when it has
  /// none, and for a document that has no notion of them.
  Future<String> notes(int index) async {
    RangeError.checkValidIndex(index, this, 'index', pageCount);
    return '';
  }

  /// What page [index] says, a paragraph to a line (for a folder of pictures,
  /// the picture's name); empty for a PDF.
  Future<String> text(int index) async {
    RangeError.checkValidIndex(index, this, 'index', pageCount);
    return '';
  }

  /// What on page [index] is not drawn as it is in the file, in words.
  Future<List<String>> warnings(int index) async {
    RangeError.checkValidIndex(index, this, 'index', pageCount);
    return const <String>[];
  }

  /// Releases the document.
  Future<void> close();
}
