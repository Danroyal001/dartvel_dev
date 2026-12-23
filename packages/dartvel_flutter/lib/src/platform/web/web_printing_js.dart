/// `printing.print` in a browser: the pages handed over, not the page.
///
/// `window.print()` prints whatever document it is called on, and the
/// application's document is a Flutter view the browser would print as one
/// clipped screen. So the pages go into a document of their own, an
/// off-screen frame holding one image per sheet, and that frame is printed.
/// What comes out is what [DVPrinting.print] was given, through the
/// browser's own dialog with its preview, its printers and Save as PDF; on
/// Android that dialog is the system's print service, so a cloud or network
/// printer the device has is there too.
///
/// The frame is built with DOM calls rather than an HTML string, so nothing
/// in the title can become markup.
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:web/web.dart' as web;

/// Called in place of the frame's `print()` by a test, with the frame's
/// document, so a headless run can inspect what would have printed without
/// opening a dialog that would hang it.
@visibleForTesting
void Function(web.Document document)? dvWebPrintOverride;

/// Prints [pages] (PNG bytes, one per sheet) and resolves when the dialog
/// has closed.
///
/// A browser does not say whether the job was sent or cancelled:
/// `afterprint` fires the same way for both. So the answer says the outcome
/// is unknown rather than claiming either.
Future<Map<String, Object?>> dvWebPrintPages(List<Uint8List> pages, {String? title}) async {
  final web.HTMLIFrameElement frame = web.document.createElement('iframe') as web.HTMLIFrameElement;
  // Off-screen rather than hidden: a frame with display:none or
  // visibility:hidden prints blank in some browsers.
  frame.style
    ..position = 'fixed'
    ..right = '0'
    ..bottom = '0'
    ..width = '0'
    ..height = '0'
    ..border = '0';
  frame.setAttribute('aria-hidden', 'true');
  frame.tabIndex = -1;
  web.document.body!.append(frame);

  final List<String> urls = <String>[];
  try {
    final web.Document document = frame.contentDocument!;
    document.title = title ?? web.document.title;
    final web.HTMLStyleElement style = document.createElement('style') as web.HTMLStyleElement;
    // One picture per sheet, as large as the sheet allows without cropping.
    style.textContent = '@page{margin:0}'
        'html,body{margin:0;padding:0}'
        'img{display:block;width:100vw;height:100vh;object-fit:contain;'
        'break-after:page;page-break-after:always}'
        'img:last-child{break-after:auto;page-break-after:auto}';
    document.head!.append(style);

    final List<Future<void>> decoded = <Future<void>>[];
    for (int index = 0; index < pages.length; index++) {
      final String url = web.URL.createObjectURL(
          web.Blob(<JSAny>[pages[index].toJS].toJS, web.BlobPropertyBag(type: 'image/png')));
      urls.add(url);
      final web.HTMLImageElement image = document.createElement('img') as web.HTMLImageElement;
      image.alt = 'Page ${index + 1} of ${pages.length}';
      image.src = url;
      document.body!.append(image);
      // A page still loading prints as an empty sheet.
      decoded.add(image.decode().toDart.then((_) {}));
    }
    await Future.wait(decoded);

    final void Function(web.Document)? override = dvWebPrintOverride;
    if (override != null) {
      override(document);
    } else {
      final Completer<void> closed = Completer<void>();
      final web.Window window = frame.contentWindow!;
      window.addEventListener('afterprint', ((web.Event _) {
        if (!closed.isCompleted) closed.complete();
      }).toJS);
      // Blocking in most browsers until the dialog closes; afterprint covers
      // the ones where it returns at once.
      window.print();
      await closed.future.timeout(const Duration(minutes: 30), onTimeout: () {});
    }
    return <String, Object?>{'pages': pages.length, 'outcomeKnown': false};
  } finally {
    frame.remove();
    for (final String url in urls) {
      web.URL.revokeObjectURL(url);
    }
  }
}
