import 'package:web/web.dart' as web;

/// The browser saves it, as its own "Save image as" does: a link to the
/// image with a file name, clicked. A cross-origin image the server does not
/// mark as a download opens instead of saving, which is the browser's rule.
bool dvPlatformCanSaveImage() => true;

void dvPlatformSaveImage(String url, String name) {
  final web.HTMLAnchorElement link = web.HTMLAnchorElement()
    ..href = url
    ..download = name
    ..rel = 'noopener';
  web.document.body?.append(link);
  link.click();
  link.remove();
}
