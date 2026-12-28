/// Handing an address or a calendar file to whatever the platform opens it
/// with, where no `links.open` or `calendar.add` binding is registered: a
/// browser, or a desktop's own opener.
library dartvel_flutter.platform.device_apis_open;

export 'device_apis_open_stub.dart'
    if (dart.library.js_interop) 'device_apis_open_web.dart'
    if (dart.library.io) 'device_apis_open_io.dart';
