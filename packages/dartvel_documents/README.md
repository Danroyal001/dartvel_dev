# dartvel_documents

PDFs, PowerPoint decks and folders of slide pictures in a Dartvel app: open a
document, count its pages, draw any page at the size it is shown, and read its
speaker notes.

```dart
import 'package:dartvel_documents/dartvel_documents.dart';

final DVDocument deck = await DVDocuments.open('/church/sunday.pptx');
print(deck.pageCount);

// A page as a widget, drawn at the pixel size it is shown at:
DVDocumentPage(document: deck, page: 3);

// Or as an image:
final ui.Image slide = await deck.renderPage(3, width: 1920);
```

## How it works

- **PowerPoint (.pptx, .ppsx)** is read and drawn by Dartvel itself, in Dart: the
  deck's zip of XML is parsed (slides in the order of its slide list, hidden
  slides left out, layouts and masters with their placeholders, the theme's
  colours and fonts, backgrounds, text with sizes, bullets and alignment,
  rectangles, rounded rectangles, ellipses, triangles, diamonds, lines,
  pictures with crop, groups, rotation and flips) and painted with `dart:ui`.
  It needs no other program, so it works on a Windows laptop with nothing else
  installed, and on the web through `DVDocuments.openBytes`. Speaker notes and
  each slide's text come from the file whichever program draws the pages.
  `renderer: DVPresentationRenderer.auto` (the default) draws natively when
  every slide is fully drawable, and hands a deck with something it cannot draw
  (a chart, a table, a diagram, a custom outline, a picture format `dart:ui`
  does not decode) to LibreOffice when that is installed; `native` and
  `libreOffice` force one. What the native painter left out is listed by
  `DVDocument.warnings(page)`. Text that does not fit its box is shrunk to fit,
  as a slide for a projector should never spill; fonts the machine lacks fall
  back to the default font.
- **A folder** is a deck of the pictures in it, in natural file-name order
  (`slide2` before `slide10`), one to a page.
- **PDF** is drawn by [PDFium](https://pdfium.googlesource.com/pdfium/),
  Chrome's PDF engine, which this package's build hook bundles into the app
  for the target: the pinned `chromium/8076` build from
  [bblanchon/pdfium-binaries](https://github.com/bblanchon/pdfium-binaries),
  downloaded once into `~/.dartvel/cache/pdfium/` and refused if its sha256
  differs from the pin in `lib/src/pdfium_release.dart`. Nothing is installed
  on the machine running the app.
- **Other presentations and office documents** (`.ppt`, `.pps`, and `.pptx`
  and `.ppsx` too when asked for or when Dartvel cannot draw a slide;
  `.odp`, `.key`, `.docx`, `.doc`, `.odt`, `.rtf`) are converted to PDF with
  LibreOffice where it is installed (on `PATH`, or its usual place on Windows
  and macOS), once per change to the file. Where it is not, opening one
  answers with `DVDocumentUnavailable` saying so, and how to fix it.
- Calls into PDFium are made one at a time; it is not thread-safe.

## Targets

| Target | PDF | Presentations |
|---|---|---|
| Linux x64 / arm64 | Yes (verified on Linux x64: opened, measured and drawn in tests) | `.pptx` natively, verified on Linux x64 (`test/pptx_test.dart`); other kinds with LibreOffice (verified with an `.odt`) |
| Windows x64 / arm64 | PDFium bundled; not yet run there | `.pptx` natively (pure Dart; not yet run there); other kinds with LibreOffice; not yet run there |
| macOS x64 / arm64 | PDFium bundled; not yet run there | With LibreOffice; not yet run there |
| Android, iOS | PDFium bundled; not yet run there | No (no LibreOffice): answers with the reason |
| Web | No: answers with the reason (a PDFium WebAssembly build is the next step) | `.pptx` natively through `openBytes` (pure Dart, compiled for the web; drawn with the browser's canvas, not yet run in a browser); nothing else |
| Fuchsia, 32-bit targets | No PDFium build: answers with the reason | No |

## Status

Unpublished (`publish_to: none`) while it is new; an app depends on it from the
Dartvel repository at a release tag, as it does on `dartvel_windowing`.
