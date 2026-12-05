/// The app's own server reading another site's page for a link's card.
///
/// `GET /_dartvel/link-preview?url=<address>` answers the card for a link to
/// another site as JSON ([DVLinkPreviewData]); `GET
/// /_dartvel/link-preview/image?url=<address>` serves the image or icon that
/// card names, through this server, so the browser never fetches a third
/// party's picture itself (the page's Content-Security-Policy and
/// cross-origin isolation are left as they are).
///
/// A server that fetches whatever address a visitor names is a server-side
/// request forgery waiting to happen, so this refuses, before any connection
/// and again after every redirect:
///
/// - anything but `http` and `https`;
/// - `localhost`, `*.localhost`, `metadata`, `*.internal`, single-label
///   names and all-numeric hosts a resolver would expand (`2130706433`);
/// - any host with ANY address that is loopback, private, carrier-grade NAT,
///   link-local (cloud metadata), multicast, reserved or documentation, IPv4
///   and IPv6 (mapped, compatible and NAT64 forms judged as IPv4).
///
/// The connection is made to the address that was checked, so a second DNS
/// answer cannot move it (DNS rebinding). At most three redirects are
/// followed, the whole read has five seconds, at most 512 KB of HTML is read
/// and only `text/html` is parsed. Results are kept a day (failures ten
/// minutes) in memory and in `DV.Cache`, and one client can make the server
/// fetch at most [DVLinkPreviewServer.fetchesPerMinute] new pages a minute.
library dartvel_core.http.link_preview_server;

import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';
import 'dart:convert';

import '../cache/dv_cache.dart' show DVCache, DVCacheTag;
import '../webhooks/webhook_resolver_unsupported.dart'
    if (dart.library.io) '../webhooks/webhook_resolver_io.dart' as resolver;
import 'client_address.dart' show DVClientAddress;
import 'link_preview.dart';
import 'public_address.dart';
import 'transport.dart';
import 'wintercg.dart';

/// A link the server will not fetch: not http(s), or somewhere inside the
/// server's own network.
class DVLinkPreviewRefusedException implements Exception {
  DVLinkPreviewRefusedException(this.url, this.reason);
  final String url;
  final String reason;
  @override
  String toString() => 'Link preview refused for $url: $reason';
}

/// A link the server tried and could not read: an error status, too many
/// redirects, a timeout, a connection failure.
class DVLinkPreviewUnavailableException implements Exception {
  DVLinkPreviewUnavailableException(this.url, this.reason);
  final String url;
  final String reason;
  @override
  String toString() => 'Link preview unavailable for $url: $reason';
}

/// The framework's link-preview endpoint. Installed as a built-in of every
/// [Router] (an application route at the same path wins).
abstract final class DVLinkPreviewServer {
  /// Where a card is asked for.
  static const String path = '/_dartvel/link-preview';

  /// Where a card's image or icon is served.
  static const String imagePath = '/_dartvel/link-preview/image';

  // --- seams and limits, for tests and for a deployment that needs others ---

  /// Every address a host resolves to.
  static Future<List<String>> Function(String host) resolveHost =
      resolver.dvWebhookResolveHost;

  /// Sends one request, without following redirects, to
  /// [DVHttpRequest.connectAddress].
  static Future<DVHttpStreamedResponse> Function(DVHttpRequest request) send =
      dvStreamHttpRequest;

  static DateTime Function() clock = DateTime.now;

  /// The whole read of one page or image, redirects included.
  static Duration timeout = const Duration(seconds: 5);

  static int maxHtmlBytes = 512 * 1024;
  static int maxImageBytes = 2 * 1024 * 1024;
  static int maxRedirects = 3;
  static Duration ttl = const Duration(hours: 24);
  static Duration failureTtl = const Duration(minutes: 10);

  /// New pages (not already cached) one client may have fetched a minute.
  static int fetchesPerMinute = 30;

  static const String _cacheTag = 'dartvel.link-preview';

  static const String _userAgent =
      'Mozilla/5.0 (compatible; DartvelLinkPreview/1.0; +https://dartvel.dev)';

  // --- state ---------------------------------------------------------------

  static final LinkedHashMap<String, _Entry> _memory =
      LinkedHashMap<String, _Entry>();
  static const int _memoryLimit = 1000;
  static final Map<String, Future<DVLinkPreviewData>> _inFlight =
      <String, Future<DVLinkPreviewData>>{};
  static final Map<String, List<DateTime>> _fetchesByClient =
      <String, List<DateTime>>{};

  /// Image addresses a preview offered: the image endpoint serves only these.
  static final LinkedHashSet<String> _offeredImages = LinkedHashSet<String>();
  static const int _offeredLimit = 4000;

  static final LinkedHashMap<String, (String, Uint8List)> _images =
      LinkedHashMap<String, (String, Uint8List)>();
  static int _imageBytes = 0;
  static const int _imageCacheBytes = 16 * 1024 * 1024;

  static void reset() {
    resolveHost = resolver.dvWebhookResolveHost;
    send = dvStreamHttpRequest;
    clock = DateTime.now;
    timeout = const Duration(seconds: 5);
    maxHtmlBytes = 512 * 1024;
    maxImageBytes = 2 * 1024 * 1024;
    maxRedirects = 3;
    ttl = const Duration(hours: 24);
    failureTtl = const Duration(minutes: 10);
    fetchesPerMinute = 30;
    _memory.clear();
    _inFlight.clear();
    _fetchesByClient.clear();
    _offeredImages.clear();
    forgetImages();
    unawaited(const DVCache().delete(const DVCacheTag(_cacheTag)).catchError((Object _) {}));
  }

  /// Drops the memory copies, keeping what `DV.Cache` holds.
  static void forgetMemory() {
    _memory.clear();
    _offeredImages.clear();
  }

  /// Drops cached image bytes.
  static void forgetImages() {
    _images.clear();
    _imageBytes = 0;
  }

  // --- the card --------------------------------------------------------------

  /// The card for [url]. Throws [DVLinkPreviewRefusedException] for an
  /// address that may not be fetched and [DVLinkPreviewUnavailableException]
  /// when it could not be read; both are remembered for [failureTtl].
  static Future<DVLinkPreviewData> preview(Uri url) async {
    _refuseScheme(url);
    final String key = _normalise(url);
    final _Entry? remembered = _remembered(key);
    if (remembered != null) return remembered.answer();
    final Future<DVLinkPreviewData>? running = _inFlight[key];
    if (running != null) return running;

    final Future<DVLinkPreviewData> work = _fromSharedCacheOrFetch(url, key);
    _inFlight[key] = work;
    try {
      return await work;
    } finally {
      _inFlight.remove(key);
    }
  }

  /// Whether [url]'s card is already known, so asking costs no fetch.
  static bool _known(Uri url) =>
      _remembered(_normalise(url)) != null || _inFlight.containsKey(_normalise(url));

  static _Entry? _remembered(String key) {
    final _Entry? entry = _memory[key];
    if (entry == null) return null;
    if (!clock().isBefore(entry.expires)) {
      _memory.remove(key);
      return null;
    }
    return entry;
  }

  static void _remember(String key, _Entry entry) {
    _memory.remove(key);
    _memory[key] = entry;
    while (_memory.length > _memoryLimit) {
      _memory.remove(_memory.keys.first);
    }
    final DVLinkPreviewData? data = entry.data;
    if (data != null) {
      for (final String? image in <String?>[data.image, data.icon]) {
        if (image != null) _offer(image);
      }
    }
  }

  static void _offer(String image) {
    _offeredImages.remove(image);
    _offeredImages.add(image);
    while (_offeredImages.length > _offeredLimit) {
      _offeredImages.remove(_offeredImages.first);
    }
  }

  static Future<DVLinkPreviewData> _fromSharedCacheOrFetch(
      Uri url, String key) async {
    final String cacheKey = 'dartvel.link-preview:$key';
    try {
      final Map<String, Object?>? shared =
          await const DVCache().get<Map<String, Object?>>(cacheKey);
      if (shared != null) {
        final int? expires = shared['expires'] is int ? shared['expires']! as int : null;
        if (expires != null &&
            clock().millisecondsSinceEpoch < expires) {
          final _Entry entry = _Entry.fromJson(shared, url.toString());
          _remember(key, entry);
          return entry.answer();
        }
      }
    } on Object {
      // A cache that cannot be read is a cache miss.
    }

    _Entry entry;
    try {
      final DVLinkPreviewData data = await _fetchCard(url);
      entry = _Entry(clock().add(ttl), data: data);
    } on DVLinkPreviewRefusedException catch (error) {
      entry = _Entry(clock().add(failureTtl), refused: error.reason);
    } on DVLinkPreviewUnavailableException catch (error) {
      entry = _Entry(clock().add(failureTtl), unavailable: error.reason);
    }
    _remember(key, entry);
    try {
      await const DVCache().set(cacheKey, entry.toJson(),
          ttl: entry.expires.difference(clock()),
          tags: <String>[_cacheTag]);
    } on Object {
      // Memory still has it.
    }
    return entry.answer(url.toString());
  }

  static Future<DVLinkPreviewData> _fetchCard(Uri url) async {
    final ({DVLinkKind kind, String label}) kind = dvLinkKindOf(url.toString());
    if (kind.kind == DVLinkKind.file) {
      // A link to a file by its name: what it is needs no fetch.
      return DVLinkPreviewData(
          url: url.toString(), kind: DVLinkKind.file, label: kind.label);
    }
    final _Fetched fetched = await _fetch(url,
        accept: 'text/html,application/xhtml+xml;q=0.9,*/*;q=0.1',
        maxBytes: maxHtmlBytes,
        wantBody: (String type) =>
            type == 'text/html' || type == 'application/xhtml+xml');
    if (fetched.body == null) {
      return DVLinkPreviewData(
        url: url.toString(),
        kind: DVLinkKind.file,
        label: dvLinkFileLabelForType(fetched.contentType),
      );
    }
    final String html = utf8.decode(fetched.body!, allowMalformed: true);
    return dvParseLinkPreview(html, fetched.finalUrl)
        .copyWith(url: url.toString());
  }

  // --- the fetch -------------------------------------------------------------

  static void _refuseScheme(Uri url) {
    if (url.scheme != 'http' && url.scheme != 'https') {
      throw DVLinkPreviewRefusedException(
          url.toString(), 'only http and https links are previewed');
    }
    if (url.host.isEmpty) {
      throw DVLinkPreviewRefusedException(url.toString(), 'it has no host');
    }
    if (url.userInfo.isNotEmpty) {
      throw DVLinkPreviewRefusedException(
          url.toString(), 'it carries a user name or password');
    }
  }

  /// The address [url]'s connection must use, after checking its host.
  static Future<String> _checkAddress(Uri url) async {
    DVLinkPreviewRefusedException refuse(String reason) =>
        DVLinkPreviewRefusedException(url.toString(), reason);
    _refuseScheme(url);
    String host = url.host.toLowerCase();
    if (host.endsWith('.')) host = host.substring(0, host.length - 1);
    final String? local = dvLocalHostName(host);
    if (local != null) throw refuse(local);

    final List<int>? literal = dvParseIpAddress(host);
    if (literal != null) {
      final String? why = dvNonPublicAddress(literal);
      if (why != null) throw refuse('"$host" is $why');
      return host;
    }
    // A public name has a dot and an alphabetic top-level label. Everything
    // else -- `intranet`, `2130706433`, `0x7f.0.0.1`, `017700000001` -- is a
    // name a resolver searches locally or reads as a number.
    final List<String> labels = host.split('.');
    if (labels.length < 2 ||
        !RegExp(r'^[a-z][a-z0-9-]*$').hasMatch(labels.last) ||
        labels.any((String label) => label.isEmpty)) {
      throw refuse('"$host" is not a public host name');
    }
    final List<String> resolved = await resolveHost(host);
    if (resolved.isEmpty) throw refuse('"$host" does not resolve');
    for (final String address in resolved) {
      final List<int>? parsed = dvParseIpAddress(address);
      if (parsed == null) {
        throw refuse('"$host" resolves to an address that could not be read');
      }
      final String? why = dvNonPublicAddress(parsed);
      if (why != null) throw refuse('"$host" resolves to $why');
    }
    return resolved.first;
  }

  /// GETs [url], following up to [maxRedirects] redirects, each checked.
  /// Reads the body only when [wantBody] accepts the content type.
  static Future<_Fetched> _fetch(
    Uri url, {
    required String accept,
    required int maxBytes,
    required bool Function(String contentType) wantBody,
  }) {
    StreamSubscription<List<int>>? reading;
    final Completer<_Fetched> done = Completer<_Fetched>();
    final Timer timer = Timer(timeout, () {
      unawaited(reading?.cancel());
      if (!done.isCompleted) {
        done.completeError(DVLinkPreviewUnavailableException(
            url.toString(), 'it did not answer in ${timeout.inMilliseconds} ms'));
      }
    });

    Future<void> run() async {
      Uri target = url;
      for (int hop = 0;; hop++) {
        final String address = await _checkAddress(target);
        if (done.isCompleted) return;
        final DVHttpStreamedResponse response = await send(DVHttpRequest(
          url: target,
          method: 'GET',
          connectAddress: address,
          headers: <String, String>{
            'accept': accept,
            'accept-language': 'en',
            'user-agent': _userAgent,
          },
        ));
        if (done.isCompleted) {
          unawaited(response.body.listen(null).cancel());
          return;
        }
        final int status = response.statusCode;
        String? header(String name) {
          for (final MapEntry<String, String> entry in response.headers.entries) {
            if (entry.key.toLowerCase() == name) return entry.value;
          }
          return null;
        }

        if (status >= 300 && status < 400) {
          unawaited(response.body.listen(null).cancel());
          final String? location = header('location');
          if (location == null) {
            throw DVLinkPreviewUnavailableException(
                url.toString(), 'a redirect with no location');
          }
          if (hop >= maxRedirects) {
            throw DVLinkPreviewUnavailableException(
                url.toString(), 'more than $maxRedirects redirects');
          }
          target = target.resolve(location.trim());
          continue;
        }
        if (status < 200 || status >= 300) {
          unawaited(response.body.listen(null).cancel());
          throw DVLinkPreviewUnavailableException(url.toString(), 'status $status');
        }
        final String contentType =
            (header('content-type') ?? '').split(';').first.trim().toLowerCase();
        if (!wantBody(contentType)) {
          unawaited(response.body.listen(null).cancel());
          if (!done.isCompleted) {
            done.complete(_Fetched(target, contentType, null));
          }
          return;
        }
        final BytesBuilder bytes = BytesBuilder(copy: false);
        final Completer<void> finished = Completer<void>();
        reading = response.body.listen(
          (List<int> chunk) {
            final int room = maxBytes - bytes.length;
            if (chunk.length >= room) {
              bytes.add(chunk.sublist(0, room));
              unawaited(reading?.cancel());
              if (!finished.isCompleted) finished.complete();
              return;
            }
            bytes.add(chunk);
          },
          onError: (Object error) {
            if (!finished.isCompleted) finished.completeError(error);
          },
          onDone: () {
            if (!finished.isCompleted) finished.complete();
          },
          cancelOnError: true,
        );
        await finished.future;
        if (!done.isCompleted) {
          done.complete(_Fetched(target, contentType, bytes.takeBytes()));
        }
        return;
      }
    }

    run().then((_) {}, onError: (Object error, StackTrace stack) {
      if (done.isCompleted) return;
      if (error is DVLinkPreviewRefusedException ||
          error is DVLinkPreviewUnavailableException) {
        done.completeError(error, stack);
      } else {
        done.completeError(
            DVLinkPreviewUnavailableException(url.toString(), '$error'), stack);
      }
    });
    return done.future.whenComplete(timer.cancel);
  }

  static String _normalise(Uri url) =>
      url.removeFragment().replace(host: url.host.toLowerCase()).toString();

  // --- the HTTP endpoints ----------------------------------------------------

  static Headers _headers(String type, {String cache = 'no-store'}) => Headers()
    ..set('content-type', type)
    ..set('x-content-type-options', 'nosniff')
    ..set('cache-control', cache);

  /// `GET /_dartvel/link-preview?url=...`
  static Future<Response> handle(Request req) async {
    final String? raw = req.url.queryParameters['url'];
    final Uri? url = raw == null || raw.length > 2048 ? null : Uri.tryParse(raw);
    if (url == null) {
      return Response.json(<String, Object?>{'error': 'a url is required'},
          status: 400, headers: _headers('application/json; charset=utf-8'));
    }
    if (url.scheme != 'http' && url.scheme != 'https' || url.host.isEmpty) {
      return Response.json(<String, Object?>{'error': 'refused'},
          status: 422, headers: _headers('application/json; charset=utf-8'));
    }
    if (!_known(url) && !_allowFetch(DVClientAddress.sourceOf(req))) {
      return Response.json(<String, Object?>{'error': 'too many previews'},
          status: 429,
          headers: _headers('application/json; charset=utf-8')
            ..set('retry-after', '60'));
    }
    try {
      final DVLinkPreviewData data = await preview(url);
      String? proxied(String? image) => image == null
          ? null
          : '$imagePath?url=${Uri.encodeQueryComponent(image)}';
      return Response.json(
        data.copyWith(image: proxied(data.image), icon: proxied(data.icon)).toJson(),
        headers: _headers('application/json; charset=utf-8',
            cache: 'private, max-age=3600'),
      );
    } on DVLinkPreviewRefusedException {
      // The reason stays in the server: it would tell a prober which of its
      // guesses resolved inside the network.
      return Response.json(<String, Object?>{'error': 'refused'},
          status: 422, headers: _headers('application/json; charset=utf-8'));
    } on DVLinkPreviewUnavailableException {
      return Response.json(<String, Object?>{'error': 'unavailable'},
          status: 502, headers: _headers('application/json; charset=utf-8'));
    }
  }

  static bool _allowFetch(String client) {
    final DateTime now = clock();
    final DateTime since = now.subtract(const Duration(minutes: 1));
    if (_fetchesByClient.length > 10000) {
      _fetchesByClient.removeWhere((String _, List<DateTime> times) =>
          times.isEmpty || times.last.isBefore(since));
    }
    final List<DateTime> times =
        _fetchesByClient.putIfAbsent(client, () => <DateTime>[]);
    times.removeWhere((DateTime time) => !time.isAfter(since));
    if (times.length >= fetchesPerMinute) return false;
    times.add(now);
    return true;
  }

  /// `GET /_dartvel/link-preview/image?url=...`: an image a preview offered,
  /// fetched with the same checks, served only when its bytes are PNG, JPEG,
  /// GIF, WebP, AVIF or ICO.
  static Future<Response> handleImage(Request req) async {
    final String? raw = req.url.queryParameters['url'];
    final Uri? url = raw == null ? null : Uri.tryParse(raw);
    if (url == null || !await _offered(raw!)) {
      return Response(404, headers: _headers('text/plain; charset=utf-8'));
    }
    (String, Uint8List)? image = _images.remove(raw);
    if (image == null) {
      try {
        final _Fetched fetched = await _fetch(url,
            accept: 'image/avif,image/webp,image/png,image/jpeg,image/gif,image/*;q=0.5',
            maxBytes: maxImageBytes + 1,
            wantBody: (String type) => type.startsWith('image/') && !type.contains('svg'));
        final Uint8List? bytes = fetched.body;
        final String? type = bytes == null || bytes.length > maxImageBytes
            ? null
            : _sniffImage(bytes);
        if (type == null) {
          return Response(502, headers: _headers('text/plain; charset=utf-8'));
        }
        image = (type, bytes!);
      } on Object {
        return Response(502, headers: _headers('text/plain; charset=utf-8'));
      }
    } else {
      _imageBytes -= image.$2.length;
    }
    _images[raw] = image;
    _imageBytes += image.$2.length;
    while (_imageBytes > _imageCacheBytes && _images.isNotEmpty) {
      final String oldest = _images.keys.first;
      _imageBytes -= _images.remove(oldest)!.$2.length;
    }
    return Response.bytes(
      200,
      image.$2,
      headers: _headers(image.$1, cache: 'public, max-age=86400')
        ..set('content-security-policy', "default-src 'none'; sandbox")
        ..set('cross-origin-resource-policy', 'same-origin')
        ..set('content-disposition', 'inline'),
    );
  }

  static Future<bool> _offered(String image) async {
    if (_offeredImages.contains(image)) return true;
    // Another instance behind the same balancer may have offered it, and
    // written the card to a shared DV.Cache.
    return false;
  }

  /// The image type [bytes] really are, or null.
  static String? _sniffImage(Uint8List b) {
    bool starts(List<int> magic, [int at = 0]) {
      if (b.length < at + magic.length) return false;
      for (int i = 0; i < magic.length; i++) {
        if (b[at + i] != magic[i]) return false;
      }
      return true;
    }

    if (starts(<int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) return 'image/png';
    if (starts(<int>[0xff, 0xd8, 0xff])) return 'image/jpeg';
    if (starts(ascii.encode('GIF87a')) || starts(ascii.encode('GIF89a'))) return 'image/gif';
    if (starts(ascii.encode('RIFF')) && starts(ascii.encode('WEBP'), 8)) return 'image/webp';
    if (starts(ascii.encode('ftypavif'), 4) || starts(ascii.encode('ftypavis'), 4)) return 'image/avif';
    if (starts(<int>[0, 0, 1, 0])) return 'image/x-icon';
    return null;
  }
}

final class _Fetched {
  _Fetched(this.finalUrl, this.contentType, this.body);
  final Uri finalUrl;
  final String contentType;
  final Uint8List? body;
}

final class _Entry {
  _Entry(this.expires, {this.data, this.refused, this.unavailable});

  final DateTime expires;
  final DVLinkPreviewData? data;
  final String? refused;
  final String? unavailable;

  DVLinkPreviewData answer([String url = '']) {
    if (data != null) return data!;
    if (refused != null) throw DVLinkPreviewRefusedException(url, refused!);
    throw DVLinkPreviewUnavailableException(url, unavailable ?? 'unavailable');
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'expires': expires.millisecondsSinceEpoch,
        if (data != null) 'data': data!.toJson(),
        if (refused != null) 'refused': refused,
        if (unavailable != null) 'unavailable': unavailable,
      };

  factory _Entry.fromJson(Map<String, Object?> json, String url) {
    final Object? data = json['data'];
    return _Entry(
      DateTime.fromMillisecondsSinceEpoch(json['expires']! as int),
      data: data is Map
          ? DVLinkPreviewData.fromJson(data.cast<String, Object?>())
          : null,
      refused: json['refused'] is String ? json['refused']! as String : null,
      unavailable: json['unavailable'] is String
          ? json['unavailable']! as String
          : (data is Map || json['refused'] is String ? null : 'unavailable'),
    );
  }
}
