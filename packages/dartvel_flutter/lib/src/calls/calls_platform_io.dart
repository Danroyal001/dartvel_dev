import 'dart:io' show Platform;

// dartvel_core has its own Platform enum (build targets), which would hide
// dart:io's.
import 'package:dartvel_core/dartvel.dart' hide Platform;

import 'android_calls_jni.dart';

/// Android has a backend. iOS, macOS, Windows and Linux do not yet: that is
/// a gap to close, not a limit of those platforms.
DVCallBackend? dvPlatformCallBackend() => Platform.isAndroid ? DVAndroidCallBackend() : null;

Future<(bool, String)> dvPlatformCallsAvailable() async {
  if (!Platform.isAndroid) return (false, DVCall.notBuiltHere);
  try {
    return await dvAndroidCallsAvailable();
  } on Object catch (error) {
    return (false, '$error');
  }
}
