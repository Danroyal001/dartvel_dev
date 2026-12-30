/// What the device and the SigmaDev SSP say to each other (the SSP's
/// `docs/PLAN.md`, "API contract (v1)"), and how Adbirt's direct-publisher
/// serve answer reads. Pure functions; imports no Flutter.
///
/// Flow: the device asks the SSP for a decision; when it names an Adbirt
/// serve address the device asks Adbirt itself (Adbirt reads the visitor's
/// country from the caller), shows Adbirt's ad on a fill and the decision's
/// house ad otherwise; a view counts once the ad has been half visible for
/// a second; a tap goes through the SSP, which counts it and sends the
/// visitor on.
library;

import 'dart:convert';

import 'config.dart';

/// A width and height in logical pixels, written `300x250`.
final class AdbirtSize {
  const AdbirtSize(this.width, this.height);

  final int width;
  final int height;

  static final RegExp _shape = RegExp(r'^(\d{1,4})x(\d{1,4})$');

  /// `300x250`, or null for anything else.
  static AdbirtSize? tryParse(String value) {
    final RegExpMatch? match = _shape.firstMatch(value.trim());
    if (match == null) return null;
    final int width = int.parse(match[1]!);
    final int height = int.parse(match[2]!);
    if (width == 0 || height == 0) return null;
    return AdbirtSize(width, height);
  }

  @override
  String toString() => '${width}x$height';

  @override
  bool operator ==(Object other) => other is AdbirtSize && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(width, height);
}

final RegExp _slotKey = RegExp(r'^[a-z0-9][a-z0-9-]{0,62}$');

/// Whether [value] is a slot key as the SSP dashboard names slots:
/// lowercase letters, digits and dashes (`home-banner`).
bool adbirtSlotKeyIsValid(String value) => _slotKey.hasMatch(value);

/// `GET https://ssp.sigmadev.digital/v1/ad?app&slot&size&uid&page`.
Uri adbirtDecisionUrl(
  AdbirtConfig config, {
  required String slot,
  AdbirtSize? size,
  String? uid,
  String? page,
}) =>
    Uri.parse('$adbirtSspBase/v1/ad').replace(queryParameters: <String, String>{
      'app': config.app,
      'slot': slot,
      if (size != null) 'size': '$size',
      if (uid != null && uid.isNotEmpty) 'uid': uid,
      if (page != null && page.isNotEmpty) 'page': page,
    });

/// Where an ad came from.
enum AdbirtSource {
  /// Adbirt filled it: an advertiser's ad, paid for.
  adbirt,

  /// Adbirt had none: one of the app owner's own products.
  house,
}

/// One ad as the device draws it: plain fields, never markup, so nothing an
/// advertiser wrote runs in the app.
final class AdbirtCreative {
  const AdbirtCreative({
    required this.source,
    required this.title,
    required this.imageUrl,
    required this.clickUrl,
    this.description = '',
    this.cta = 'Learn more',
    this.advertiserDomain,
    this.impressionUrls = const <Uri>[],
    this.width,
    this.height,
  });

  final AdbirtSource source;
  final String title;
  final String description;

  /// The button's words.
  final String cta;
  final Uri imageUrl;

  /// Where a tap ends up: Adbirt's signed click link, or the house ad's own
  /// SSP click link. The device always opens it through the SSP
  /// ([adbirtClickUrl]).
  final Uri clickUrl;

  /// The advertiser's domain, shown as "Ad by bakery.example" where known.
  final String? advertiserDomain;

  /// Adbirt's own view links, called once the ad has been seen: this is
  /// what bills the advertiser and credits the publisher.
  final List<Uri> impressionUrls;
  final int? width;
  final int? height;
}

/// The SSP's answer to [adbirtDecisionUrl].
final class AdbirtDecision {
  const AdbirtDecision({
    required this.show,
    required this.reason,
    required this.impressionEvent,
    required this.clickEvent,
    this.requestId = '',
    this.size,
    this.adbirtServeUrl,
    this.house,
    this.noFillEvent,
  });

  /// False when the app should show nothing here: `ads_off`, `capped`,
  /// `unknown_app`, `unknown_slot`, `paused`.
  final bool show;
  final String reason;
  final String requestId;
  final AdbirtSize? size;

  /// Adbirt's serve address for this view, asked from the device. Null when
  /// the slot has no Adbirt slot linked: then the house ad shows.
  final Uri? adbirtServeUrl;

  /// The ad shown when Adbirt has none.
  final AdbirtCreative? house;
  final Uri impressionEvent;
  final Uri? noFillEvent;
  final Uri clickEvent;

  /// Reads the decision; throws [FormatException] for one without its event
  /// links, which could be shown but never counted.
  factory AdbirtDecision.fromJson(Map<String, Object?> json) {
    final bool show = json['show'] == true;
    final Map<String, Object?> events = _map(json['events']);
    final Uri? impression = _https(events['impression']);
    final Uri? click = _https(events['click']);
    if (show && (impression == null || click == null)) {
      throw const FormatException('a decision that shows an ad carries its impression and click links');
    }
    final Map<String, Object?> size = _map(json['size']);
    final Object? width = size['w'];
    final Object? height = size['h'];
    final Map<String, Object?> house = _map(json['house']);
    final Uri? houseImage = _https(house['imageUrl']);
    final Uri? houseClick = _https(house['clickUrl']);
    final Uri? serve = _https(_map(json['adbirt'])['serveUrl']);
    return AdbirtDecision(
      show: show,
      reason: _text(json['reason'], 40, show ? 'ok' : 'no_ad'),
      requestId: _text(json['requestId'], 80, ''),
      size: width is int && height is int && width > 0 && height > 0 ? AdbirtSize(width, height) : null,
      adbirtServeUrl: serve != null && serve.host == adbirtServeHost && serve.path == '/api/serve' ? serve : null,
      house: houseImage == null || houseClick == null
          ? null
          : AdbirtCreative(
              source: AdbirtSource.house,
              title: _text(house['title'], 90, 'Sponsored'),
              description: _text(house['description'], 140, ''),
              cta: _text(house['cta'], 25, 'Learn more'),
              imageUrl: houseImage,
              clickUrl: houseClick,
            ),
      impressionEvent: impression ?? Uri(),
      noFillEvent: _https(events['nofill']),
      clickEvent: click ?? Uri(),
    );
  }

  /// [body] read as a decision, or null when it is not one.
  static AdbirtDecision? tryParse(String body) {
    try {
      final Object? json = jsonDecode(body);
      if (json is! Map) return null;
      return AdbirtDecision.fromJson(json.cast<String, Object?>());
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }
}

/// The host Adbirt serves direct-publisher ads from.
const String adbirtServeHost = 'dsp.adbirt.com';

/// Adbirt's `GET /api/serve` answer: the ad on a fill, null otherwise
/// (`{"fill": false}`), or when the ad has no https image to show.
AdbirtCreative? adbirtServedCreative(Map<String, Object?> json) {
  if (json['fill'] != true) return null;
  final Map<String, Object?> ad = _map(json['ad']);
  final Uri? image = _https(ad['imageUrl']);
  final Uri? click = _https(ad['clickUrl']);
  if (image == null || click == null) return null;
  final Object? pixels = ad['impressionUrls'];
  final Object? width = ad['width'];
  final Object? height = ad['height'];
  final Object? domain = ad['advertiserDomain'];
  return AdbirtCreative(
    source: AdbirtSource.adbirt,
    title: _text(ad['title'], 90, 'Sponsored'),
    description: _text(ad['description'], 140, ''),
    cta: _text(ad['cta'], 25, 'Learn more'),
    imageUrl: image,
    clickUrl: click,
    advertiserDomain: domain is String && domain.isNotEmpty ? domain : null,
    impressionUrls: <Uri>[
      if (pixels is List)
        for (final Object? pixel in pixels)
          if (_https(pixel) case final Uri url) url,
    ],
    width: width is int ? width : null,
    height: height is int ? height : null,
  );
}

/// The link a tap opens: the SSP counts the click, then sends the visitor
/// to the ad's own click link (Adbirt counts it there and sends them on to
/// the advertiser). A house ad's link is already the SSP's.
Uri adbirtClickUrl(AdbirtDecision decision, AdbirtCreative creative) {
  if (creative.source == AdbirtSource.house) return creative.clickUrl;
  return decision.clickEvent.replace(queryParameters: <String, String>{
    ...decision.clickEvent.queryParameters,
    'src': 'adbirt',
    'to': creative.clickUrl.toString(),
  });
}

/// The SSP impression link with the source of the ad that was seen.
Uri adbirtImpressionEventUrl(AdbirtDecision decision, AdbirtCreative creative) =>
    decision.impressionEvent.replace(queryParameters: <String, String>{
      ...decision.impressionEvent.queryParameters,
      'src': creative.source.name,
    });

Map<String, Object?> _map(Object? value) => value is Map ? value.cast<String, Object?>() : const <String, Object?>{};

Uri? _https(Object? value) {
  if (value is! String || value.isEmpty || value.length > 4096) return null;
  final Uri? uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  if (uri.scheme == 'https') return uri;
  // A local SSP while developing.
  if (uri.scheme == 'http' && (uri.host == 'localhost' || uri.host == '127.0.0.1')) return uri;
  return null;
}

String _text(Object? value, int max, String fallback) {
  if (value is! String) return fallback;
  final String text = value.replaceAll(RegExp(r'[\u0000-\u001f\u007f]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty) return fallback;
  return text.length > max ? '${text.substring(0, max - 1).trimRight()}…' : text;
}
