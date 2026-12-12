import 'documents.dart';

/// The web has no PDFium yet and no file paths: opening by path answers with
/// the reason. A .pptx in memory opens through `DVDocuments.openBytes`.
Future<DVDocument> dvOpenDocument(String path, DVPresentationRenderer renderer) async => throw DVDocumentUnavailable(
    path, 'Documents open by path in the desktop and mobile apps; this browser build has no PDF engine yet. A .pptx opens from its bytes.');

/// The web cannot run LibreOffice.
String? dvFindLibreOffice() => null;
