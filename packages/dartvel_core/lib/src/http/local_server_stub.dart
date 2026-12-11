/// A browser cannot listen for requests; see `local_server.dart`.
library;

import 'dart:async';

import 'wintercg.dart';

/// Answers a request, or returns null to let the next thing (the files) have it.
typedef DVLocalHandler = FutureOr<Response?> Function(Request request);

/// An HTTP server inside the app's own process. Not available where the app
/// runs in a browser: [start] throws [UnsupportedError].
final class DVLocalServer {
  DVLocalServer._();

  int get port => throw UnsupportedError('A browser cannot run a local server.');
  String get host => throw UnsupportedError('A browser cannot run a local server.');
  bool get isLan => false;
  Uri get url => throw UnsupportedError('A browser cannot run a local server.');
  Future<List<Uri>> lanUrls() async => const <Uri>[];
  Future<void> close() async {}

  static Future<DVLocalServer> start({
    required DVLocalHandler handler,
    int port = 0,
    bool lan = false,
    String? token,
    String? staticDirectory,
    int maxBodyBytes = 1024 * 1024,
    void Function(Object error, StackTrace stack)? onError,
  }) =>
      throw UnsupportedError('A browser cannot run a local server.');
}
