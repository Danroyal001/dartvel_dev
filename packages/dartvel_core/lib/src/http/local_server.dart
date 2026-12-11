/// An HTTP server inside the app's own process.
///
/// For a desktop app that is controlled from outside: a second operator's
/// phone, a Stream Deck or Bitfocus Companion, a script. The framework's own
/// server (`dartvel_shelf`) serves a built web app from a separate process;
/// nothing ran a [Request] to [Response] handler inside the app itself.
///
/// Safe by default, because an app that drives a projector or a till must not
/// be driven by whatever web page its operator has open:
///
/// * it listens on this computer only. The LAN is a choice ([lan]) and needs
///   a [token];
/// * with no token, a request from another site (`Sec-Fetch-Site:
///   cross-site`, or an `Origin` that is not this computer) is refused, and
///   so is a `Host` that is not this computer's own name, which is what a DNS
///   rebinding attack sends;
/// * with a token, a request without it gets a bare 401 before the handler is
///   run, and the handler never sees the token in the URL.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'wintercg.dart';

/// Answers a request, or returns null to let the next thing (the files) have it.
typedef DVLocalHandler = FutureOr<Response?> Function(Request request);

final class DVLocalServer {
  DVLocalServer._(this._server, this.isLan, this._token, this._handler, this._root, this._maxBodyBytes, this._onError) {
    _server.listen(_serve, onError: (Object error, StackTrace stack) => _onError?.call(error, stack));
  }

  final HttpServer _server;
  final String? _token;
  final DVLocalHandler _handler;
  final String? _root;
  final int _maxBodyBytes;
  final void Function(Object error, StackTrace stack)? _onError;

  /// Whether it listens on the LAN rather than on this computer only.
  final bool isLan;

  /// Starts listening.
  ///
  /// [port] 0 takes a free one. [lan] listens on every network the computer
  /// is on, and throws [ArgumentError] unless a [token] is given.
  /// [staticDirectory] is served for requests the [handler] declines (a built
  /// web app: a path with no file name falls back to its `index.html`).
  /// A body over [maxBodyBytes] is answered with 413. [onError] hears what a
  /// handler threw; the caller got a 500 that says nothing about it.
  static Future<DVLocalServer> start({
    required DVLocalHandler handler,
    int port = 0,
    bool lan = false,
    String? token,
    String? staticDirectory,
    int maxBodyBytes = 1024 * 1024,
    void Function(Object error, StackTrace stack)? onError,
  }) async {
    final String? secret = token == null || token.isEmpty ? null : token;
    if (lan && secret == null) {
      throw ArgumentError.value(token, 'token', 'a server on the LAN needs a token');
    }
    final HttpServer server = await HttpServer.bind(
      lan ? InternetAddress.anyIPv4 : InternetAddress.loopbackIPv4,
      port,
    );
    return DVLocalServer._(server, lan, secret, handler, staticDirectory, maxBodyBytes, onError);
  }

  int get port => _server.port;

  /// The address it listens on: 127.0.0.1, or 0.0.0.0 for the LAN.
  String get host => _server.address.address;

  /// Where this computer reaches it.
  Uri get url => Uri(scheme: 'http', host: '127.0.0.1', port: port, path: '/');

  /// Where other computers on the LAN reach it; empty unless [isLan].
  Future<List<Uri>> lanUrls() async {
    if (!isLan) return const <Uri>[];
    final List<NetworkInterface> interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    return <Uri>[
      for (final NetworkInterface interface in interfaces)
        for (final InternetAddress address in interface.addresses)
          if (!address.isLoopback) Uri(scheme: 'http', host: address.address, port: port, path: '/'),
    ];
  }

  Future<void> close() => _server.close(force: true);

  static const Set<String> _thisComputer = <String>{'localhost', '127.0.0.1', '[::1]', '::1'};

  static bool _isThisComputer(String host) => _thisComputer.contains(host.toLowerCase());

  Future<void> _serve(HttpRequest raw) async {
    try {
      final int? refusal = _refuse(raw);
      if (refusal != null) {
        await _send(raw, Response.text(refusal == 401 ? 'Unauthorized' : 'Forbidden', status: refusal));
        return;
      }
      final BytesBuilder body = BytesBuilder(copy: false);
      if (raw.contentLength > _maxBodyBytes) {
        await _send(raw, Response.text('Too large', status: 413));
        return;
      }
      await for (final List<int> chunk in raw) {
        body.add(chunk);
        if (body.length > _maxBodyBytes) {
          await _send(raw, Response.text('Too large', status: 413));
          return;
        }
      }
      final Uri url = _withoutToken(raw.uri);
      final Headers headers = Headers();
      raw.headers.forEach((String name, List<String> values) {
        for (final String value in values) {
          headers.append(name, value);
        }
      });
      final Request request = Request(
        method: raw.method,
        url: Uri(
          scheme: 'http',
          host: raw.requestedUri.host,
          port: raw.requestedUri.port,
          path: url.path,
          query: url.hasQuery ? url.query : null,
        ),
        headers: headers,
        bodyStream: Stream<List<int>>.value(body.takeBytes()),
      );
      Response? response;
      try {
        response = await _handler(request);
      } on Object catch (error, stack) {
        _onError?.call(error, stack);
        await _send(raw, Response.text('Something went wrong.', status: 500));
        return;
      }
      response ??= await _file(raw);
      await _send(raw, response ?? Response.text('Not found', status: 404));
    } on Object catch (error, stack) {
      _onError?.call(error, stack);
      try {
        await raw.response.close();
      } on Object {
        // The caller is gone.
      }
    }
  }

  /// The status to refuse with, or null to carry on.
  int? _refuse(HttpRequest raw) {
    final String? token = _token;
    if (token != null) {
      final String? header = raw.headers.value('authorization');
      final String? given = header != null && header.toLowerCase().startsWith('bearer ')
          ? header.substring(7).trim()
          : raw.uri.queryParameters['token'];
      return given != null && _sameSecret(given, token) ? null : 401;
    }
    // No token: only this computer's own pages and plain clients get in.
    final String? host = raw.headers.host;
    if (host == null || !_isThisComputer(host)) return 403;
    if (raw.headers.value('sec-fetch-site')?.toLowerCase() == 'cross-site') return 403;
    final String? origin = raw.headers.value('origin');
    if (origin != null) {
      final String? originHost = Uri.tryParse(origin)?.host;
      if (originHost == null || !_isThisComputer(originHost)) return 403;
    }
    return null;
  }

  /// Equal secrets, in time that does not say how many leading bytes matched.
  static bool _sameSecret(String given, String secret) {
    final List<int> a = utf8.encode(given);
    final List<int> b = utf8.encode(secret);
    int difference = a.length ^ b.length;
    for (int i = 0; i < b.length; i++) {
      difference |= (i < a.length ? a[i] : 0) ^ b[i];
    }
    return difference == 0;
  }

  static Uri _withoutToken(Uri uri) {
    if (!uri.queryParameters.containsKey('token')) return uri;
    final Map<String, String> rest = Map<String, String>.of(uri.queryParameters)..remove('token');
    return uri.replace(queryParameters: rest.isEmpty ? null : rest);
  }

  Future<void> _send(HttpRequest raw, Response response) async {
    final HttpResponse out = raw.response;
    out.statusCode = response.status;
    response.headers.forEachValue((String name, String value) => out.headers.add(name, value));
    if (out.headers.value('x-content-type-options') == null) out.headers.set('x-content-type-options', 'nosniff');
    if (out.headers.value('cache-control') == null) out.headers.set('cache-control', 'no-store');
    final bool head = raw.method == 'HEAD';
    final Uint8List? whole = response.bufferedBytes;
    if (whole != null) {
      out.contentLength = whole.length;
      if (!head) out.add(whole);
    } else if (response.body != null && !head) {
      await out.addStream(response.body!.stream);
    }
    await out.close();
  }

  Future<Response?> _file(HttpRequest raw) async {
    final String? rootPath = _root;
    if (rootPath == null || (raw.method != 'GET' && raw.method != 'HEAD')) return null;
    final List<String> segments = <String>[];
    for (final String segment in raw.uri.pathSegments) {
      if (segment.isEmpty) continue;
      if (segment == '..' || segment == '.' || segment.contains('/') || segment.contains(r'\') || segment.contains('\x00')) {
        return Response.text('Forbidden', status: 403);
      }
      segments.add(segment);
    }
    final Directory root = Directory(rootPath);
    if (!await root.exists()) return null;
    final String canonicalRoot = await root.resolveSymbolicLinks();
    Future<File?> inside(List<String> parts) async {
      final File file = File('$canonicalRoot/${parts.join('/')}');
      if (!await file.exists()) return null;
      final String real = await file.resolveSymbolicLinks();
      return real.startsWith('$canonicalRoot/') ? File(real) : null;
    }

    File? file = segments.isEmpty ? null : await inside(segments);
    if (file == null) {
      // A route (no file name) is the single-page app's; a missing file is not.
      final bool hasExtension = segments.isNotEmpty && segments.last.contains('.');
      if (hasExtension) return null;
      file = await inside(<String>['index.html']);
      if (file == null) return null;
    }
    final String name = file.uri.pathSegments.last;
    final Headers headers = Headers()
      ..set('content-type', _mime(name))
      ..set('content-length', '${await file.length()}');
    return Response(200, headers: headers, body: file.openRead());
  }

  static String _mime(String name) {
    final int dot = name.lastIndexOf('.');
    final String extension = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
    return switch (extension) {
      'html' || 'htm' => 'text/html; charset=utf-8',
      'js' || 'mjs' => 'text/javascript; charset=utf-8',
      'css' => 'text/css; charset=utf-8',
      'json' || 'map' => 'application/json; charset=utf-8',
      'wasm' => 'application/wasm',
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'svg' => 'image/svg+xml',
      'ico' => 'image/x-icon',
      'txt' => 'text/plain; charset=utf-8',
      'xml' => 'application/xml; charset=utf-8',
      'woff2' => 'font/woff2',
      'woff' => 'font/woff',
      'ttf' => 'font/ttf',
      'otf' => 'font/otf',
      _ => 'application/octet-stream',
    };
  }
}
