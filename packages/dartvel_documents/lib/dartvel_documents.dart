/// Documents in a Dartvel app: PDFs rendered by PDFium, which the build
/// bundles for each target, and presentations converted with LibreOffice
/// where it is installed. See the README for what each target can open.
library;

export 'src/document_page.dart';
export 'src/pptx/pptx_reader.dart' show dvNaturalCompare;
export 'src/documents.dart'
    show DVDocument, DVDocumentUnavailable, DVDocuments, DVPresentationRenderer, dvConvertedExtensions, dvNativePresentationExtensions, dvSlidePictureExtensions;
export 'src/pdfium_release.dart' show dvPdfiumRelease;
