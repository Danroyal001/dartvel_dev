/// In a browser: a `mailto:` or `sms:` address is followed by the page, and
/// an event is downloaded as an `.ics` file, which a phone's browser hands
/// straight to its calendar.
library;

import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// The schemes a page hands to another app. Anything else would navigate
/// the app away.
const Set<String> _handedOver = <String>{'mailto', 'sms', 'tel'};

Future<bool> dvOpenExternalUri(Uri uri) async {
  if (!_handedOver.contains(uri.scheme)) return false;
  web.window.location.href = uri.toString();
  return true;
}

Future<bool> dvOpenCalendarFile(String ics, String name) async {
  final web.Blob blob = web.Blob(
    <JSAny>[ics.toJS].toJS,
    web.BlobPropertyBag(type: 'text/calendar;charset=utf-8'),
  );
  final String url = web.URL.createObjectURL(blob);
  final web.HTMLAnchorElement link =
      web.document.createElement('a') as web.HTMLAnchorElement
        ..href = url
        ..download = name
        ..style.display = 'none';
  web.document.body?.append(link);
  link.click();
  link.remove();
  // After the click has been handled, not before: revoking at once cancels
  // the download in some browsers.
  Future<void>.delayed(
    const Duration(seconds: 30),
    () => web.URL.revokeObjectURL(url),
  );
  return true;
}
