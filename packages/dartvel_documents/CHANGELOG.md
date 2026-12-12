## 0.13.20 — 2026-11-05

- Version aligned with dartvel_core 0.13.20.

## Unreleased

- PowerPoint (.pptx, .ppsx) is read and drawn by Dartvel itself, in Dart (`archive` and `xml`, painted with `dart:ui`): slides in the order of the slide list, hidden slides left out, layouts and masters with placeholder inheritance, theme colours and fonts, backgrounds, text with sizes, bullets, alignment and shrink-to-fit, rectangles, rounded rectangles, ellipses, triangles, diamonds, lines, pictures with crop, groups, rotation and flips. It needs no LibreOffice, so a Windows laptop with nothing else installed opens a deck, and it works on the web through `DVDocuments.openBytes`. `DVDocuments.open(path, renderer:)` takes `DVPresentationRenderer.auto` (native when every slide is drawable, LibreOffice when it is installed and a slide has something native cannot draw), `native` or `libreOffice`.
- `DVDocument.notes(page)`, `text(page)` and `warnings(page)`: a slide's speaker notes, its words, and what was left out of the drawing (a chart, a table, a diagram, a custom outline, an undecodable picture). Notes and text come from the file whichever program draws the pages, including a deck LibreOffice drew.
- A folder is a deck of its pictures in natural file-name order (`DVDocuments.open(folder)`), and `DVDocuments.openPictures` makes one from bytes. `DVDocument` is now an abstract class with defaults for the new members rather than an interface. `DVDocuments.openBytes` opens a .pptx from memory.
- Not drawn natively: tables, charts, SmartArt, custom outlines, gradients beyond a linear one, text effects, animations and transitions, embedded video, EMF/WMF pictures. They are listed by `warnings`, and drawn by LibreOffice when it is there.

- `dartvel_documents` compiles for the web: PDFium sits behind a conditional import, and on the web `DVDocuments.open` answers `DVDocumentUnavailable` with the reason. Its first version imported `dart:ffi` from the public library, which broke Media-Bits' web build.
- First version: `DVDocuments.open`, `DVDocument.pageCount`, `pageSize`, `renderPage`, `close`, and the `DVDocumentPage` widget. PDF through a bundled, sha256-pinned PDFium (`chromium/8076`); presentations and office documents through LibreOffice where installed; a reason (`DVDocumentUnavailable`) everywhere else. Verified on Linux x64.
