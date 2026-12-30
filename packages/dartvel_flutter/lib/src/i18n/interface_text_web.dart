/// Changed interface text in the browser: the block the server wrote into
/// the page, and the per-language JSON from the same origin.
library;

import 'dart:js_interop';

import 'package:dartvel_core/dartvel.dart' show dvInterfaceTextElementId;
import 'package:web/web.dart' as web;

String? dvInterfaceTextInPage() =>
    web.document.getElementById(dvInterfaceTextElementId)?.textContent;

/// One request, revalidated with the ETag the browser kept (`no-cache`), so
/// an unchanged language is a 304.
Future<String?> dvFetchInterfaceText(String path) async {
  final web.Response response = await web.window
      .fetch(
        path.toJS,
        web.RequestInit(
          method: 'GET',
          credentials: 'same-origin',
          cache: 'no-cache',
        ),
      )
      .toDart;
  if (response.status != 200) {
    // The body of any other answer (a 404 is the site's whole not-found
    // page) is cancelled, never left unread: an unread body keeps the
    // request open in the browser for as long as the page lives, so the
    // page never goes network-idle (3.50.14 release gate).
    await response.body?.cancel().toDart;
    return null;
  }
  return (await response.text().toDart).toDart;
}
