/// GStreamer for applications, behind a conditional export so the web build
/// never sees dart:ffi.
library dartvel_flutter.platform.linux.gstreamer_api;

export 'gstreamer_unsupported.dart' if (dart.library.ffi) 'gstreamer_ffi.dart';
