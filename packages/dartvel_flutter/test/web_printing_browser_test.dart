@TestOn('browser')
library;

// printing.print in a real browser. The dialog itself would hang a headless
// run, so the frame's print() is replaced and the document it would have
// printed is inspected instead: one decoded image per page, in order, at
// full size, titled, and the frame gone afterwards.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/platform/web/web_printing_js.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

// 2x1 and 1x2 PNGs, so each page is identifiable by its shape.
final Uint8List wide = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAYAAAD0In+KAAAADklEQVR4nGP4z8DwH4QBEfcD/ePF9e8AAAAASUVORK5CYII=');
final Uint8List tall = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAACCAYAAACZgbYnAAAAEElEQVR4nGP4z8DwnwFEAAAT9gP9uKbxygAAAABJRU5ErkJggg==');

void main() {
  setUpAll(() => expect(DVWebBindings.register(), isTrue));
  tearDownAll(DVWebBindings.unregister);
  tearDown(() => dvWebPrintOverride = null);

  test('the pages are printed, one decoded image per sheet, in order', () async {
    final List<(int, int)> sizes = <(int, int)>[];
    String? printedTitle;
    int frames = -1;
    dvWebPrintOverride = (web.Document document) {
      printedTitle = document.title;
      frames = web.document.querySelectorAll('iframe').length;
      final web.NodeList images = document.querySelectorAll('img');
      for (int index = 0; index < images.length; index++) {
        final web.HTMLImageElement image = images.item(index)! as web.HTMLImageElement;
        expect(image.complete, isTrue, reason: 'a page still loading prints blank');
        sizes.add((image.naturalWidth, image.naturalHeight));
      }
    };

    final DVPrintResult result = await const DVPrinting().print(pages: <Uint8List>[wide, tall], title: 'Invoice 42');

    expect(sizes, <(int, int)>[(2, 1), (1, 2)]);
    expect(printedTitle, 'Invoice 42');
    expect(frames, 1);
    expect(web.document.querySelectorAll('iframe').length, 0, reason: 'the frame is removed after');
    expect(result.pages, 2);
    expect(result.outcomeKnown, isFalse, reason: 'a browser does not say Print from Cancel');
  });

  test('a title cannot become markup', () async {
    int scripts = -1;
    dvWebPrintOverride = (web.Document document) => scripts = document.querySelectorAll('script').length;
    await const DVPrinting().print(pages: <Uint8List>[wide], title: '</title><script>alert(1)</script>');
    expect(scripts, 0);
  });
}
