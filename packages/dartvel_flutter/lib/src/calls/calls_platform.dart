/// The running target's [DVCallBackend], behind a conditional import so a
/// web build never sees JNI and a device build never sees `package:web`.
library dartvel_flutter.calls.platform;

export 'calls_platform_unsupported.dart'
    if (dart.library.js_interop) 'calls_platform_web.dart'
    if (dart.library.ffi) 'calls_platform_io.dart';
