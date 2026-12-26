import 'package:dartvel_core/dartvel.dart';

/// A target with neither a browser nor FFI: no calls.
DVCallBackend? dvPlatformCallBackend() => null;

Future<(bool, String)> dvPlatformCallsAvailable() async => (false, DVCall.notBuiltHere);
