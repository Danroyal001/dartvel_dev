/// Page data on request: the Web Server Rendering pipeline's pure parts.
///
/// Request received, route resolved, page data resolved, auth and
/// visibility checked, SEO and structured data generated, favicon selected,
/// raw semantic text generated, Flutter bootstrap embedded. The preview
/// server and the generated backend's server both render through these,
/// so the page a developer previews is the page the server sends.
library;

import 'dart:async';
import 'dart:convert';

import '../annotations/model_access.dart' show DVModelAccess;
import '../data/record_preview.dart' show DVRecordPreview;
import '../cache/adapters.dart';
import '../tenancy/tenants.dart';
import 'asset_http_policy.dart';
import 'capture_data.dart' show dvCapturedPageWords;
import 'page_rows.dart' show dvFitPageRows;
import 'document_form.dart' show DVDocumentForm, dvDocumentFormState, dvWithDocumentForms;
import 'model_page_access.dart';
import 'page_text.dart';
import 'rendered_page_cache.dart' show dvIsTrackingQueryParameter, dvWithoutTrackingQuery;
import 'route_page.dart' show DVRoutePage, dvRenderRoutePage;
import 'route_target.dart';
import 'seo_head.dart';
import '../media/image_variants.dart' show DVImageVariants;
import 'ssr_first.dart' show dvIsSsrFirst;
import 'ssr_first_layout.dart' show dvHasSsrFirstTheme, dvSsrThemeClass;

/// How page data is waited for on a request.
enum DVPageDataMode {
  /// Resolved on every request, before the page is sent.
  await_,

  /// Resolved once and kept for the ttl.
  cache,

  /// A kept page is sent at once, stale or not, and refreshed behind it.
  staleWhileRevalidate,

  /// Never resolved on the server; the client renders the data.
  defer,
}

/// How a rendered page goes out: `dartvel.web.server.streaming`.
enum DVPageStreaming {
  /// One buffered response, sent when the page is done. `false`.
  off,

  /// The head as its own write, then the body -- both after the data has
  /// resolved, because the head carries the data's title. `true`.
  head,

  /// The shell's head at once, before the data: every preload, the splash,
  /// the bootstrap, so the browser downloads while the server queries. The
  /// title and the rest of the head the data writes follow when the data
  /// does, then the body. `shell`.
  ///
  /// What it costs is the status code. 200 is on the wire before the data
  /// says whether the record exists or may be seen, so a missing, hidden or
  /// unauthorized record is answered as a page marked
  /// `<meta name="robots" content="noindex">` with none of the data in it --
  /// a soft 404 -- and a resolver that throws gets the route's own page,
  /// marked the same way. A route the router guards is never sent early: it
  /// waits for the data and answers with its real status, as `head` does,
  /// because a signed-out request to a guarded page must look exactly like
  /// one to a page that does not exist.
  shell,
}

/// `dartvel.web.server` in pubspec.yaml.
class DVWebServerSettings {
  const DVWebServerSettings({
    this.pageDataMode = DVPageDataMode.await_,
    this.cacheTtl = const Duration(seconds: 60),
    Duration? staleFor,
    bool streaming = false,
    DVPageStreaming? streamingMode,
    this.cache,
    this.http = const DVAssetHttpPolicy(),
  })  : _staleFor = staleFor,
        streamingMode = streamingMode ??
            (streaming ? DVPageStreaming.head : DVPageStreaming.off);

  final DVPageDataMode pageDataMode;
  final Duration cacheTtl;

  final Duration? _staleFor;

  /// How long past the ttl a kept page may still be served while it is
  /// refreshed behind the response. The ttl again unless the declaration
  /// says otherwise: a stale window of nothing makes
  /// stale-while-revalidate mean the same as awaiting.
  Duration get staleFor => _staleFor ?? cacheTtl;

  /// How a page goes out; see [DVPageStreaming].
  final DVPageStreaming streamingMode;

  /// Whether a page goes out in more than one write, whichever way.
  bool get streaming => streamingMode != DVPageStreaming.off;

  /// Where a cache lives when it is shared -- `redis` -- and null for this
  /// process's memory.
  final String? cache;

  /// How long browsers and shared caches may keep what the server sends:
  /// `dartvel.web.server.http`.
  final DVAssetHttpPolicy http;

  static const Map<String, DVPageDataMode> _modes = <String, DVPageDataMode>{
    'await': DVPageDataMode.await_,
    'cache': DVPageDataMode.cache,
    'stale-while-revalidate': DVPageDataMode.staleWhileRevalidate,
    'defer': DVPageDataMode.defer,
  };

  static String _name(DVPageDataMode mode) =>
      _modes.entries.firstWhere((MapEntry<String, DVPageDataMode> e) => e.value == mode).key;

  static DVWebServerSettings parse(Object? section) {
    final Map<Object?, Object?> m = section is Map ? section : const <Object?, Object?>{};
    final Object? ttl = m['cacheTtlSeconds'];
    final Object? stale = m['staleForSeconds'];
    return DVWebServerSettings(
      pageDataMode: _modes['${m['pageDataMode'] ?? 'await'}'] ?? DVPageDataMode.await_,
      cacheTtl: ttl is num ? Duration(seconds: ttl.toInt()) : const Duration(seconds: 60),
      staleFor: stale is num ? Duration(seconds: stale.toInt()) : null,
      // true and false as they always were; `shell` and `head` by name. An
      // unknown word is off: a typo is not a way to turn it on.
      streamingMode: switch (m['streaming']) {
        true || 'head' => DVPageStreaming.head,
        'shell' => DVPageStreaming.shell,
        _ => DVPageStreaming.off,
      },
      cache: m['cache'] is String ? m['cache']! as String : null,
      http: DVAssetHttpPolicy.parse(m['http']),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'pageDataMode': _name(pageDataMode),
        'cacheTtlSeconds': cacheTtl.inSeconds,
        'staleForSeconds': staleFor.inSeconds,
        // The two old values written as they always were, so a manifest an
        // older server reads still means what it meant.
        'streaming': switch (streamingMode) {
          DVPageStreaming.off => false,
          DVPageStreaming.head => true,
          DVPageStreaming.shell => 'shell',
        },
        if (cache != null) 'cache': cache,
        // Only when declared, so a manifest without it reads as it always did.
        if (http.toJson().isNotEmpty) 'http': http.toJson(),
      };
}

/// A page's head, split into what no render of its shell changes and what a
/// render writes from the page's data.
///
/// `streaming: shell` sends [opening] and [fixed] before the data exists and
/// [written] after it, so the two have to be cut where rendering cannot reach
/// across: [fixed] is identical in every render of one shell, which is the
/// whole of what makes it safe to send first.
class DVHeadParts {
  const DVHeadParts({
    required this.opening,
    required this.fixed,
    required this.written,
    required this.rest,
  });

  /// Everything up to and including the `<head>` tag.
  final String opening;

  /// The head with everything data writes taken out: base, charset,
  /// viewport, preloads, styles, scripts -- in the order the shell has them.
  final String fixed;

  /// What data writes, in document order: the marked SEO block, a stray
  /// title or description, the icon, the structured data.
  final String written;

  /// `</head>` and everything after it.
  final String rest;
}

/// What a render writes into a head from page data. Kept to exactly what
/// dvSeoApply, dvApplyFavicon and dvApplyPageExtras touch: anything else here
/// would be sent late for no reason, and anything missing would be sent early
/// with the wrong value.
final RegExp _writtenByData = RegExp(
  r'<!-- dartvel:seo -->.*?<!-- /dartvel:seo -->\n?'
  r'|<!--dv:ld-->.*?<!--/dv:ld-->\n?'
  r'|<title>.*?</title>\n?'
  r'''|<meta\s+name=["']description["'][^>]*>\n?'''
  r'''|<link[^>]*rel="(?:shortcut )?icon"[^>]*>\n?''',
  dotAll: true,
  caseSensitive: false,
);

/// [page]'s head split by [DVHeadParts], or null when it has no head.
DVHeadParts? dvHeadParts(String page) {
  final RegExpMatch? open =
      RegExp(r'<head(\s[^>]*)?>', caseSensitive: false).firstMatch(page);
  final int close = page.indexOf('</head>');
  if (open == null || close < open.end) return null;
  final String inner = page.substring(open.end, close);
  final StringBuffer fixed = StringBuffer();
  final StringBuffer written = StringBuffer();
  var at = 0;
  for (final RegExpMatch piece in _writtenByData.allMatches(inner)) {
    fixed.write(inner.substring(at, piece.start));
    written.write(piece.group(0));
    at = piece.end;
  }
  fixed.write(inner.substring(at));
  return DVHeadParts(
    opening: page.substring(0, open.end),
    fixed: fixed.toString(),
    written: written.toString(),
    rest: page.substring(close),
  );
}

/// What `dartvel.seo` said about the site as a whole, carried in the
/// manifest so a server can use it.
///
/// A build reads the pubspec and writes these into the shell's head. A server
/// then renders a route over that shell, and `dvSeoApply` replaces the whole
/// marked block -- so anything the render is not given is not merely left
/// alone, it is removed. Without this the web-server target served every page
/// with no description, no image and no site name, which is worse than the
/// shell it started from and looks fine in a browser.
///
/// These are a floor, not an override. A page that resolved its own
/// description keeps it; a page that resolved nothing falls back here rather
/// than to nothing.
class DVSiteSeo {
  const DVSiteSeo({this.name, this.description, this.image});

  /// `og:site_name` -- the site, not the page. Distinct from the shell's
  /// `<title>`, which is the homepage's title and only looks like a name.
  final String? name;
  final String? description;

  /// Relative is fine; it is made absolute against the site's URL where it
  /// is written, because a link preview fetches it with no base.
  final String? image;

  bool get isEmpty => name == null && description == null && image == null;

  static DVSiteSeo parse(Object? section) {
    final Map<Object?, Object?> m =
        section is Map ? section : const <Object?, Object?>{};
    String? at(String key) => m[key] is String ? m[key]! as String : null;
    return DVSiteSeo(
      name: at('name'),
      description: at('description'),
      image: at('image'),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        if (name != null) 'name': name,
        if (description != null) 'description': description,
        if (image != null) 'image': image,
      };
}

/// What a request resolved to: the route pattern it matched and the
/// parameters the path filled in.
class DVPageRequest {
  const DVPageRequest({required this.path, required this.pattern, required this.params, this.headers = const <String, String>{}, this.query = const <String, String>{}});

  final String path;
  final String pattern;
  final Map<String, String> params;

  /// The query string's parameters (`/search?q=vpn` is `{'q': 'vpn'}`), so a
  /// page's data can render a search on the server.
  final Map<String, String> query;

  /// The request's headers, for a resolver that checks who is asking.
  final Map<String, String> headers;
}

enum DVPageVisibility { public, hidden, unauthorized }

/// A page's data, resolved on request: what the head, the structured data
/// and the crawler-visible text are made from. Every value is untrusted --
/// a title is whatever is in the database -- and escaped where it lands.
class DVPageData {
  const DVPageData({
    required this.title,
    this.description,
    this.image,
    this.favicon,
    this.text = const <String>[],
    this.document = const <DVDocumentBlock>[],
    this.structuredData,
    this.visibility = DVPageVisibility.public,
    this.slots = const <String, String>{},
    this.rows = const <String, List<Map<String, String>>>{},
  }) : redirect = null;

  /// Only the text that changes by request, written into the page the build
  /// captured: each entry fills the text a widget marked with
  /// `DVModifier.pageSlot(name)`. Everything else the capture holds -- the
  /// head, the form, the rest of the text -- is served as captured, so a
  /// date or "today's menu" is the request's and never the build's.
  const DVPageData.slots(this.slots, {this.rows = const <String, List<Map<String, String>>>{}})
      : title = '',
        description = null,
        image = null,
        favicon = null,
        text = const <String>[],
        document = const <DVDocumentBlock>[],
        structuredData = null,
        visibility = DVPageVisibility.public,
        redirect = null;

  /// An answer that sends the browser to [to], with [status] and a real
  /// `Location`, rather than a page: a dead link (an expired pairing, a guest
  /// link for a stay that ended) sent on to where it can go. [to] is a typed
  /// route of this application (`DVRoutes.start`, with `withQuery` for a
  /// query); anything else -- another host, a scheme, `//` -- is refused,
  /// since a redirect to wherever data points is an open redirect. Returned
  /// for the `/404` pattern it redirects a path no route serves.
  factory DVPageData.redirect(
    DVRouteTarget to, {
    DVRedirectStatus status = DVRedirectStatus.temporary,
  }) {
    final String path = to.path;
    if (!path.startsWith('/') ||
        path.startsWith('//') ||
        path.contains('\\') ||
        path.contains(RegExp(r'[\x00-\x20]'))) {
      throw ArgumentError.value(path, 'to',
          'is a route of this application, such as /start');
    }
    return DVPageData._redirect(DVPageRedirect(path, status));
  }

  const DVPageData._redirect(this.redirect)
      : title = '',
        description = null,
        image = null,
        favicon = null,
        text = const <String>[],
        document = const <DVDocumentBlock>[],
        structuredData = null,
        visibility = DVPageVisibility.public,
        slots = const <String, String>{},
        rows = const <String, List<Map<String, String>>>{};

  /// Where this answer sends the browser instead of being a page; null for a
  /// page.
  final DVPageRedirect? redirect;

  final String title;
  final String? description;
  final String? image;

  /// A favicon for this page, replacing the shell's.
  final String? favicon;
  final List<String> text;

  /// The page's content as a document: headings, paragraphs and links, for
  /// a reader without the app (a screen reader before it loads, a printer, a
  /// crawler, a browser with scripting off). Takes the place of [text] when
  /// set; plain lines cannot carry a heading level or a link.
  final List<DVDocumentBlock> document;

  /// Whether the document holds a form ([DVDocumentBlock.form]), whose
  /// request parts are drawn per request.
  bool get hasForm => document.any((DVDocumentBlock block) => block.form != null);

  /// JSON-LD, written as the page's structured data.
  final Map<String, Object?>? structuredData;
  final DVPageVisibility visibility;

  /// Request-time text for the captured page, by slot name (see
  /// [DVPageData.slots]). Empty for a page whose data is its whole document.
  final Map<String, String> slots;

  /// Request-time rows of each list the app marked `DVModifier.pageRow(name)`:
  /// one map of slot name to text per row, in order. The captured page is
  /// laid out with as many rows as the request has, each saying its own text
  /// in its slots (page_rows.dart); what follows the list moves with it.
  final Map<String, List<Map<String, String>>> rows;

  /// The page as JSON, for a cache shared between servers.
  Map<String, Object?> toJson() => <String, Object?>{
        'title': title,
        if (description != null) 'description': description,
        if (image != null) 'image': image,
        if (favicon != null) 'favicon': favicon,
        if (text.isNotEmpty) 'text': text,
        if (document.isNotEmpty) 'document': <Map<String, Object?>>[for (final DVDocumentBlock block in document) block.toJson()],
        if (structuredData != null) 'structuredData': structuredData,
        if (visibility != DVPageVisibility.public) 'visibility': visibility.name,
        if (slots.isNotEmpty) 'slots': slots,
        if (rows.isNotEmpty) 'rows': rows,
        if (redirect != null)
          'redirect': <String, Object?>{'to': redirect!.to, 'status': redirect!.status.code},
      };

  /// A page from what [toJson] wrote. Throws [FormatException] for anything
  /// that is not one, so a cache holding something else is ignored rather
  /// than served as a page with no title.
  factory DVPageData.fromJson(Map<String, Object?> json) {
    final Object? kept = json['redirect'];
    if (kept is Map && kept['to'] is String) {
      return DVPageData.redirect(DVRouteTarget(kept['to']! as String),
          status: DVRedirectStatus.values.firstWhere(
              (DVRedirectStatus s) => s.code == kept['status'],
              orElse: () => DVRedirectStatus.temporary));
    }
    final Object? title = json['title'];
    if (title is! String) {
      throw const FormatException('a kept page has no title, so it is not a page');
    }
    return DVPageData(
      title: title,
      description: json['description'] as String?,
      image: json['image'] as String?,
      favicon: json['favicon'] as String?,
      text: <String>[for (final Object? line in (json['text'] as List?) ?? const <Object?>[]) '$line'],
      document: <DVDocumentBlock>[
        for (final Object? block in (json['document'] as List?) ?? const <Object?>[])
          if (block is Map) DVDocumentBlock.fromJson(block.cast<String, Object?>()),
      ],
      structuredData: json['structuredData'] is Map
          ? (json['structuredData']! as Map).cast<String, Object?>()
          : null,
      visibility: DVPageVisibility.values.firstWhere(
        (DVPageVisibility v) => v.name == json['visibility'],
        orElse: () => DVPageVisibility.public,
      ),
      slots: <String, String>{
        for (final MapEntry<Object?, Object?> entry in ((json['slots'] as Map?) ?? const <Object?, Object?>{}).entries)
          '${entry.key}': '${entry.value}',
      },
      rows: <String, List<Map<String, String>>>{
        for (final MapEntry<Object?, Object?> list in ((json['rows'] as Map?) ?? const <Object?, Object?>{}).entries)
          if (list.value is List)
            '${list.key}': <Map<String, String>>[
              for (final Object? row in list.value! as List)
                if (row is Map) <String, String>{for (final MapEntry<Object?, Object?> slot in row.entries) '${slot.key}': '${slot.value}'},
            ],
      },
    );
  }
}

/// The attribute that marks request-time text in a captured page. The build
/// writes it on a `<span>` inside the paragraph or heading, so the `<p>` and
/// `<hN>` every other reader matches on stay as they are.
const String dvPageSlotAttribute = 'data-dv-slot';

final RegExp _dvPageSlot = RegExp('<span $dvPageSlotAttribute="([^"]*)">([^<]*)</span>');

/// [html] with each marked slot's text replaced by its entry in [slots],
/// escaped. A slot [slots] does not name keeps its captured text.
String dvFillPageSlots(String html, Map<String, String> slots) {
  if (slots.isEmpty || !html.contains(dvPageSlotAttribute)) return html;
  const HtmlEscape element = HtmlEscape(HtmlEscapeMode.element);
  return html.replaceAllMapped(_dvPageSlot, (Match match) {
    final String? value = slots[match.group(1)!];
    if (value == null) return match.group(0)!;
    return '<span $dvPageSlotAttribute="${match.group(1)}">${element.convert(value)}</span>';
  });
}

/// One piece of a page's server-rendered document: a heading, a paragraph or
/// a link. Typed rather than HTML, so the framework escapes every value and
/// decides which links are safe to write -- a resolver reads untrusted rows.
class DVDocumentBlock {
  const DVDocumentBlock.heading(this.text, {int level = 2, this.anchor})
      : kind = 'heading',
        level = level < 2 ? 2 : (level > 6 ? 6 : level),
        href = null,
        src = null,
        width = null,
        height = null,
        sizes = null,
        form = null;
  const DVDocumentBlock.paragraph(this.text, {this.anchor})
      : kind = 'paragraph',
        level = null,
        href = null,
        src = null,
        width = null,
        height = null,
        sizes = null,
        form = null;
  const DVDocumentBlock.link(this.text, this.href, {this.anchor})
      : kind = 'link',
        level = null,
        src = null,
        width = null,
        height = null,
        sizes = null,
        form = null;

  /// A picture, with [alt] as its text: what a reader without images, a
  /// screen reader and a crawler get. [width] and [height] are its intrinsic
  /// size, so the browser keeps its space and nothing jumps as it loads.
  /// Written only for a relative, http or https [src]; anything else is its
  /// alt text alone.
  ///
  /// On a server that resizes [src] (a Studio Media upload, an allowed remote
  /// picture) the `<img>` also lists its smaller copies as a `srcset`, and
  /// [sizes] says how wide it is drawn (`100vw` when not given), so a phone
  /// downloads a copy its screen needs rather than the original.
  const DVDocumentBlock.image(String alt, String this.src, {this.width, this.height, this.sizes})
      : kind = 'image',
        text = alt,
        level = null,
        href = null,
        form = null,
        anchor = null;

  /// A form posting to a backend function, which works with scripting off
  /// (see `document_form.dart`): where the captured page draws it, the
  /// capture is served with its fields made the form for this request
  /// (`DVDocumentForm.inCapture`); otherwise the form is written here. A
  /// page that has one is never kept whole.
  const DVDocumentBlock.form(DVDocumentForm this.form)
      : kind = 'form',
        text = '',
        level = null,
        href = null,
        src = null,
        width = null,
        height = null,
        sizes = null,
        anchor = null;

  /// The block from what [toJson] wrote; an unknown kind reads as a paragraph.
  factory DVDocumentBlock.fromJson(Map<String, Object?> json) {
    final String text = '${json['text'] ?? ''}';
    final String? anchor = json['anchor'] is String ? json['anchor']! as String : null;
    return switch (json['kind']) {
      'heading' => DVDocumentBlock.heading(text, level: (json['level'] as num?)?.toInt() ?? 2, anchor: anchor),
      'link' => DVDocumentBlock.link(text, json['href'] as String?, anchor: anchor),
      'form' when json['form'] is Map =>
          DVDocumentBlock.form(DVDocumentForm.fromJson((json['form']! as Map).cast<String, Object?>())),
      'image' => DVDocumentBlock.image(text, '${json['src'] ?? ''}',
          width: (json['width'] as num?)?.toInt(), height: (json['height'] as num?)?.toInt(), sizes: json['sizes'] as String?),
      _ => DVDocumentBlock.paragraph(text, anchor: anchor),
    };
  }

  /// The block's own id on the page, so `#<anchor>` links straight to it
  /// and is shareable: a comment's `comment-42`. Written as the element's
  /// `id` only when [dvIsPageAnchor] admits it; the same id the page's
  /// `DVModifier.anchor` gives the box once Flutter has taken over.
  final String? anchor;

  final String kind;
  final String text;

  /// h2 to h6: the page's title is its one h1.
  final int? level;
  final String? href;

  /// An image's source; null for every other kind.
  final String? src;

  /// An image's intrinsic size in pixels, when known.
  final int? width;
  final int? height;

  /// How wide an image is drawn, as a `sizes` attribute; null for 100vw.
  final String? sizes;
  /// A form's declaration; null for every other kind.
  final DVDocumentForm? form;

  Map<String, Object?> toJson() => <String, Object?>{
        'kind': kind,
        'text': text,
        if (level != null) 'level': level,
        if (href != null) 'href': href,
        if (src != null) 'src': src,
        if (width != null) 'width': width,
        if (height != null) 'height': height,
        if (sizes != null) 'sizes': sizes,
        if (form != null) 'form': form!.toJson(),
        if (anchor != null) 'anchor': anchor,
      };

  /// The block as HTML. A link is written only for a relative address or an
  /// http, https or mailto one; anything else (javascript:, data:, a
  /// protocol-relative //host) is written as its text alone.
  ///
  /// [variants] are the server's resized copies: with them an image carries
  /// a `srcset` and `sizes` (see [DVImageVariants.srcset]); without, it is
  /// written as it always was.
  String toHtml({DVImageVariants? variants}) {
    const HtmlEscape element = HtmlEscape(HtmlEscapeMode.element);
    const HtmlEscape attribute = HtmlEscape(HtmlEscapeMode.attribute);
    final String label = element.convert(text);
    final String? own = anchor;
    final String id = own != null && dvIsPageAnchor(own) ? ' id="$own"' : '';
    switch (kind) {
      case 'form':
        return form!.toHtml(dvDocumentFormState());
      case 'heading':
        return '<h$level$id>$label</h$level>';
      case 'link':
        final String target = href ?? '';
        if (_dvSafeDocumentHref(target)) {
          return '<p$id><a href="${attribute.convert(target)}">$label</a></p>';
        }
        return '<p$id>$label</p>';
      case 'image':
        final String source = src ?? '';
        if (dvSafeImageSource(source)) {
          final String? srcset = variants?.srcset(source, width: width);
          return '<img src="${attribute.convert(source)}" alt="${attribute.convert(text)}"'
              '${srcset == null ? '' : ' srcset="${attribute.convert(srcset)}" sizes="${attribute.convert(sizes ?? '100vw')}"'}'
              '${width == null ? '' : ' width="$width"'}${height == null ? '' : ' height="$height"'}'
              ' loading="lazy" decoding="async">';
        }
        return '<p$id>$label</p>';
      default:
        return '<p$id>$label</p>';
    }
  }
}

/// Whether [id] may name a place on a page: a letter, then letters, digits,
/// `-`, `_`, `:` and `.`, at most 128 of them -- nothing that needs
/// escaping in an attribute or a URL fragment.
bool dvIsPageAnchor(String id) =>
    RegExp(r'^[A-Za-z][A-Za-z0-9_:.-]{0,127}$').hasMatch(id);

/// Whether [source] may be a picture's address in a page: a path on the
/// site, or an http or https address. Refused: an empty one, a
/// protocol-relative `//host`, one with a space, control character or
/// backslash, and every other scheme (`javascript:`, `data:`, `mailto:`).
/// [DVDocumentBlock.image] writes no `<img>` for a refused source, and a
/// module showing pictures from records checks with this too.
bool dvSafeImageSource(String source) {
  if (!_dvSafeDocumentHref(source)) return false;
  final Uri uri = Uri.parse(source);
  return !uri.hasScheme || const <String>{'http', 'https'}.contains(uri.scheme.toLowerCase());
}

bool _dvSafeDocumentHref(String target) {
  if (target.isEmpty || target.startsWith('//')) return false;
  if (target.contains(RegExp(r'[\x00-\x20\\]'))) return false;
  final Uri? uri = Uri.tryParse(target);
  if (uri == null) return false;
  return !uri.hasScheme || const <String>{'http', 'https', 'mailto'}.contains(uri.scheme.toLowerCase());
}

typedef DVPageDataResolver = FutureOr<DVPageData?> Function(DVPageRequest request);

/// The path's parameters under [pattern], or null when it does not match.
Map<String, String>? dvRouteParams(String pattern, String path) {
  if (pattern == path) return const <String, String>{};
  if (!pattern.contains(':')) return null;
  final List<String> patternParts = pattern.split('/');
  final List<String> pathParts = path.split('/');
  if (patternParts.length != pathParts.length) return null;
  final Map<String, String> params = <String, String>{};
  for (var i = 0; i < patternParts.length; i++) {
    final String segment = patternParts[i];
    if (segment.startsWith(':')) {
      params[segment.substring(1)] = Uri.decodeComponent(pathParts[i]);
    } else if (segment != pathParts[i]) {
      return null;
    }
  }
  return params;
}

/// The first of [patterns] that [path] matches, with its parameters, and
/// [query] without its tracking parameters ([dvIsTrackingQueryParameter]):
/// an ad's click id and utm_* tags are for the page's client code, and a
/// resolver handed them -- and the data cache keyed on them -- kept a page
/// per click.
DVPageRequest? dvMatchRoute(String path, Iterable<String> patterns, {Map<String, String> headers = const <String, String>{}, Map<String, String> query = const <String, String>{}}) {
  for (final String pattern in patterns) {
    final Map<String, String>? params = dvRouteParams(pattern, path);
    if (params != null) return DVPageRequest(path: path, pattern: pattern, params: params, headers: headers, query: dvWithoutTrackingQuery(query));
  }
  return null;
}

/// [siteUrl] joined with [path], no trailing slash.
String dvCanonicalUrl(String siteUrl, String path) {
  final String base = siteUrl.replaceAll(RegExp(r'/+$'), '');
  final String trimmed = path.replaceAll(RegExp(r'/+$'), '');
  return trimmed.isEmpty ? base : '$base$trimmed';
}

/// The shell as the page for [path]: the head from [title] and the rest,
/// the crawler-visible text from [text].
String dvRenderRoute({
  required String shell,
  required String path,
  required String title,
  List<String> text = const <String>[],
  String? siteUrl,
  String? description,
  String? image,
  String? siteName,
}) {
  // The image is made absolute against the site, not against the page's
  // own URL: joined to the canonical it pointed at /products/1/img/x.png,
  // which is not where the asset is.
  final String html = dvSeoApply(
    shell,
    dvSeoHead(
      title: title,
      description: description,
      siteUrl: siteUrl == null ? null : dvCanonicalUrl(siteUrl, path),
      image: dvAbsoluteAsset(image, siteUrl),
      siteName: siteName,
    ),
  );
  return dvApplyPageText(html, text, path: path);
}

/// The shell as the page for [path] from [data], through the one render
/// function every route goes through, [dvRenderRoutePage].
///
/// [route] is what the build wrote into the manifest for this route: its
/// hreflang alternates, robots and schema type, which the data does not
/// carry. The data's title, description, image, icon, document and JSON-LD
/// win over the route's; [description] and [image] are the site's, the last
/// resort. This used to be a second path that dropped the alternates and the
/// robots meta and put the JSON-LD somewhere else, so a data model's page
/// lost both on web-server and could carry two structured-data blocks.
String dvRenderPage({
  required String shell,
  required String path,
  required DVPageData data,
  String? siteUrl,
  String? siteName,
  String? description,
  String? image,
  DVRoutePage? route,
  bool minify = true,
}) {
  // A list whose length changes by request: the captured page with the
  // request's rows (page_rows.dart), or, when the capture cannot lay them
  // out, no captured page, so the request's document is served.
  if ((data.rows.isNotEmpty || data.document.isNotEmpty) && route?.html != null) {
    final DVRoutePage captured = route!;
    String? html = data.rows.isEmpty ? captured.html : dvFitPageRows(captured.html!, data.rows);
    if (html != null && data.document.isNotEmpty) html = _dvLinksSaid(dvFillPageSlots(html, data.slots), data.document);
    route = DVRoutePage(
      route: captured.route,
      title: captured.title,
      description: captured.description,
      siteUrl: captured.siteUrl,
      image: captured.image,
      imageWidth: captured.imageWidth,
      imageHeight: captured.imageHeight,
      siteName: captured.siteName,
      alternates: captured.alternates,
      defaultAlternate: captured.defaultAlternate,
      favicon: captured.favicon,
      schemaType: captured.schemaType,
      robots: captured.robots,
      content: captured.content,
      html: html,
      text: captured.text,
      structuredData: captured.structuredData,
      confirmed: captured.confirmed,
    );
  }
  return _dvRenderPage(
    shell: shell,
    path: path,
    data: data,
    siteUrl: siteUrl,
    siteName: siteName,
    description: description,
    image: image,
    route: route,
    minify: minify,
  );
}

String _dvRenderPage({
  required String shell,
  required String path,
  required DVPageData data,
  String? siteUrl,
  String? siteName,
  String? description,
  String? image,
  DVRoutePage? route,
  bool minify = true,
}) {
  // SSR-first, and the captured page already says every word of the data's
  // document (see [_dvCaptureSaysIt]) and draws its form, if it has one.
  final String? captured = _dvCaptureSaysIt(shell, data, route)
      ? _dvCaptureWithForm(data, data.slots.isEmpty ? route!.html! : dvFillPageSlots(route!.html!, data.slots))
      : null;
  return captured != null
        // The captured page, laid out in the app's look, under the data's
        // head.
        ? dvRenderRoutePage(
            minify: minify,
            shell,
            DVRoutePage(
              route: path,
              title: data.title,
              description: data.description ?? description ?? route!.description,
              siteUrl: siteUrl ?? route!.siteUrl,
              image: data.image ?? image ?? route!.image,
              // The size only goes with the route's own picture (a card the
              // build drew), never with the record's image or the app's.
              imageWidth: data.image == null && image == null ? route!.imageWidth : null,
              imageHeight: data.image == null && image == null ? route!.imageHeight : null,
              siteName: siteName ?? route!.siteName,
              alternates: route!.alternates,
              defaultAlternate: route.defaultAlternate,
              favicon: data.favicon ?? route.favicon,
              schemaType: route.schemaType,
              robots: route.robots,
              content: route.content,
              html: captured,
              text: route.text,
              structuredData: data.structuredData ?? route.structuredData,
              confirmed: _dvConfirmed(data),
            ),
          )
        : _dvSlotsOnly(data) && route != null
        // The captured page, with the request's text in its slots.
        ? dvRenderRoutePage(
            minify: minify,
            shell,
            DVRoutePage(
              route: path,
              title: route.title,
              description: route.description ?? description,
              siteUrl: siteUrl ?? route.siteUrl,
              image: route.image ?? image,
              imageWidth: route.image == null ? null : route.imageWidth,
              imageHeight: route.image == null ? null : route.imageHeight,
              siteName: route.siteName ?? siteName,
              alternates: route.alternates,
              defaultAlternate: route.defaultAlternate,
              favicon: route.favicon,
              schemaType: route.schemaType,
              robots: route.robots,
              content: route.content,
              html: route.html == null ? null : dvFillPageSlots(route.html!, data.slots),
              text: route.text,
              structuredData: route.structuredData,
              confirmed: _dvConfirmed(data),
            ),
          )
        : dvRenderRoutePage(
      minify: minify,
      shell,
      DVRoutePage(
        route: path,
        title: data.title,
        description: data.description ?? description ?? route?.description,
        siteUrl: siteUrl ?? route?.siteUrl,
        image: data.image ?? image ?? route?.image,
        imageWidth: data.image == null && image == null ? route?.imageWidth : null,
        imageHeight: data.image == null && image == null ? route?.imageHeight : null,
        siteName: siteName ?? route?.siteName,
        alternates: route?.alternates ?? const <String, String>{},
        defaultAlternate: route?.defaultAlternate,
        favicon: data.favicon ?? route?.favicon,
        schemaType: route?.schemaType,
        robots: route?.robots,
        // SSR-first with no capture of this page (a parameterised route's
        // document, written from the data): laid out in the app's look the
        // build worked out from the pages it captured (dvSsrFirstTheme).
        html: switch (_dvDocumentHtml(data)) {
          final String document => dvInSsrFirstTheme(shell, document),
          null => null,
        },
        text: data.document.isEmpty ? data.text : const <String>[],
        structuredData: data.structuredData,
      ),
    );
}

/// [captured] with the data's form made a working form for this request
/// ([DVDocumentForm.inCapture]); [captured] itself when the data has no form,
/// and null when the capture does not draw it, or the data has more than one.
String? _dvCaptureWithForm(DVPageData data, String captured) {
  final List<DVDocumentForm> forms = <DVDocumentForm>[
    for (final DVDocumentBlock block in data.document)
      if (block.form != null) block.form!,
  ];
  if (forms.isEmpty) return captured;
  if (forms.length > 1) return null;
  return forms.single.inCapture(captured, dvDocumentFormState());
}

/// Whether, with SSR-first, the captured page of [route] already says every
/// word of [data]'s document, so the capture is served in its place.
///
/// SSR-first shows the server-rendered document from the first paint, laid
/// out in the app's look from what the build captured. A data document is
/// written by hand -- headings, paragraphs and links -- and has no layout, so
/// served in place of the capture it was a plain reading column until the
/// app took over (ChopDesk's sign-in and landing pages, whose documents
/// repeat what the app says). Where every heading, paragraph and link label
/// of the document is in the capture's text, and every link's address is
/// one of its links, the document says nothing the capture does not; the
/// captured page is served, under the data's title, description and
/// structured data. A document with anything more (a job list, today's
/// menu, a record's page) is the request's own and is served as it is.
bool _dvCaptureSaysIt(String shell, DVPageData data, DVRoutePage? route) {
  // As it is served: each slot saying the request's text.
  final String? captured = route?.html == null ? null : dvFillPageSlots(route!.html!, data.slots);
  if (data.document.isEmpty || captured == null || !captured.contains('class="dvl"')) return false;
  if (!dvIsSsrFirst(shell)) return false;
  // Its text, the names its labels give and the words its decor paints: a
  // card's summary the app paints inside a link is on the screen too.
  final String text = _dvWords(dvCapturedPageWords(captured));
  final Set<String> hrefs = <String>{
    for (final RegExpMatch match in RegExp(r'<a\b[^>]*\bhref="([^"]*)"').allMatches(captured))
      _dvSamePath(_dvEntities(match.group(1)!)),
  };
  for (final DVDocumentBlock block in data.document) {
    final String words = _dvWords(block.text);
    if (words.isNotEmpty && !text.contains(words)) return false;
    if (block.href != null && !hrefs.contains(_dvSamePath(block.href!))) return false;
  }
  return true;
}

/// [html] with each link of the request's data that the request's [document]
/// names by the same words, but to an address the page does not link to,
/// going where the document says: the hotel's own phone behind "Call 0803 555 0199", a room's own
/// page behind its card. The link then says the request's, so it is no
/// longer the capture's sample (capture_data.dart).
String _dvLinksSaid(String html, List<DVDocumentBlock> document) {
  final RegExp anchors = RegExp(r'<a\b([^>]*)>([\s\S]*?)</a>');
  final RegExp address = RegExp(r'\shref="([^"]*)"');
  final Set<String> linked = <String>{
    for (final RegExpMatch anchor in anchors.allMatches(html))
      if (address.firstMatch(anchor.group(1)!) case final RegExpMatch href) _dvEntities(href.group(1)!),
  };
  final Set<String> wanted = <String>{for (final DVDocumentBlock block in document) if (block.href != null) block.href!};
  String out = html;
  for (final DVDocumentBlock block in document) {
    final String? target = block.href;
    if (target == null || linked.contains(target)) continue;
    final Uri? uri = Uri.tryParse(target);
    if (!_dvSafeDocumentHref(target) && !(uri != null && uri.scheme.toLowerCase() == 'tel' && !target.contains(RegExp(r'[\x00-\x20\\]')))) continue;
    final String words = _dvWords(block.text);
    if (words.isEmpty) continue;
    for (final RegExpMatch anchor in anchors.allMatches(out)) {
      final String attributes = anchor.group(1)!;
      final RegExpMatch? href = address.firstMatch(attributes);
      if (href == null || wanted.contains(_dvEntities(href.group(1)!))) continue;
      // Only a link the build knows is the request's: one whose words or
      // address said the capture's sample, or whose words are a slot. Any
      // other link under another address is another link.
      if (!attributes.contains(' data-dv-data=') && !anchor.group(2)!.contains('data-dv-slot=')) continue;
      final RegExpMatch? name = RegExp(r'\saria-label="([^"]*)"').firstMatch(attributes);
      final String said = _dvWords(anchor.group(2)!.replaceAll(RegExp(r'<[^>]*>'), ' '));
      if (said != words && (name == null || _dvWords(name.group(1)!) != words)) continue;
      const HtmlEscape attribute = HtmlEscape(HtmlEscapeMode.attribute);
      final String opened = attributes
          .replaceFirst(address, ' href="${attribute.convert(target)}"')
          .replaceAll(RegExp(r'\sdata-dv-data="[^"]*"'), '');
      out = out.replaceRange(anchor.start, anchor.start + 2 + attributes.length + 1, '<a$opened>');
      linked.add(target);
      break;
    }
  }
  return out;
}

/// What [data] says, for the captured runs drawn from the project's capture
/// answers: a run is served only when these words say it (capture_data.dart).
String _dvConfirmed(DVPageData data) => <String>[
      data.title,
      ...data.text,
      for (final DVDocumentBlock block in data.document) block.text,
      ...data.slots.values,
      for (final List<Map<String, String>> list in data.rows.values)
        for (final Map<String, String> row in list) ...row.values,
    ].join(' \n ');

/// [href] with no trailing slash, unless it is the root: a module's index
/// resolves under its mount as `/contact/`, the page data names the mount as
/// `/contact`, and both are the same page.
String _dvSamePath(String href) => href.length > 1 && href.endsWith('/') ? href.substring(0, href.length - 1) : href;

/// [html] text as plain words: entities decoded, spaces folded, lower case.
String _dvWords(String html) =>
    _dvEntities(html).replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();

String _dvEntities(String html) => html
    .replaceAllMapped(RegExp(r'&#(x?)([0-9a-fA-F]+);'), (Match match) {
      final int? code = int.tryParse(match.group(2)!, radix: match.group(1)!.isEmpty ? 10 : 16);
      return code == null ? match.group(0)! : String.fromCharCode(code);
    })
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&nbsp;', ' ')
    .replaceAll('&amp;', '&');

/// Data that only fills slots: no title, text or document of its own.
bool _dvSlotsOnly(DVPageData data) =>
    (data.slots.isNotEmpty || data.rows.isNotEmpty) && data.title.isEmpty && data.text.isEmpty && data.document.isEmpty;

/// [data]'s document as the page's own HTML -- the title as its h1, then
/// every block -- or null when it has none.
String? _dvDocumentHtml(DVPageData data) {
  if (data.document.isEmpty) return null;
  final StringBuffer content = StringBuffer()
    ..writeln('<h1>${const HtmlEscape(HtmlEscapeMode.element).convert(data.title)}</h1>');
  for (final DVDocumentBlock block in data.document) {
    content.writeln(block.toHtml(variants: DVImageVariants.served));
  }
  return content.toString();
}

/// Where a federated route sends the reader, with the request's own
/// parameters put back into it.
///
/// A mounted micro-site serves its own HTML, so the parent answers the path
/// and hands the reader on. Empty when [location] is not somewhere to send
/// anybody: a manifest is data and can be edited, and redirecting to whatever
/// string it happens to hold is how an open redirect starts. Only http and
/// https, and only with a host.
///
/// In core rather than in either server because both of them redirect, and a
/// second copy of this guard is a second place for it to be relaxed.
String dvFederatedTarget(String location, DVPageRequest matched) {
  var target = location;
  matched.params.forEach((String name, String value) {
    // The reader asked for one product; sending them to the module's index
    // would lose the only part of the request that mattered.
    target = target.replaceAll(':$name', Uri.encodeComponent(value));
  });
  final Uri? parsed = Uri.tryParse(target);
  if (parsed == null) return '';
  if (parsed.scheme != 'http' && parsed.scheme != 'https') return '';
  if (parsed.host.isEmpty) return '';
  return target;
}

/// [page] cut where a streamed response should flush: the head as the first
/// piece, the rest after it.
///
/// One page, one rule, because both servers stream and each had its own idea
/// of where the cut goes. A document with no `</head>` -- a shell somebody
/// hand-wrote, or one a plugin rewrote -- is a single piece rather than an
/// error, since a page that arrives whole is worth more than a correct
/// complaint.
List<String> dvPageChunks(String page) {
  const String close = '</head>';
  final int end = page.indexOf(close);
  if (end < 0) return <String>[page];
  return <String>[
    page.substring(0, end + close.length),
    page.substring(end + close.length),
  ];
}

/// The file a web-server build writes beside its shell: each route
/// pattern's own deferred parts and first-frame images.
const String dvRoutePreloadsFile = 'dartvel_prefetch.json';

/// Each served route's own preloads, from [dvRoutePreloadsFile].
///
/// A static build writes each page's preloads into that page. A server
/// answers every route from one shell, so it has no page to write them into
/// and names them per request instead -- by the pattern the request matched,
/// which is what the build keyed them by.
///
/// Read leniently: an entry this does not recognise is skipped, and a key it
/// does not know (an image's laid-out slot, say) is ignored, because a
/// preload list is an optimisation and a mangled one must not stop a page.
class DVRoutePreloads {
  const DVRoutePreloads._(this._routes,
      [this._wasm = const <String, List<String>>{},
      this._engines = DVWasmEngines.chromiumOnly]);

  /// No manifest, or nothing in it.
  static const DVRoutePreloads none =
      DVRoutePreloads._(<String, List<(String, String)>>{});

  /// Each pattern's links, as (address, `as`).
  final Map<String, List<(String, String)>> _routes;

  /// Each pattern's deferred wasm modules, named only to a browser that will
  /// run the wasm app ([dvWasmModulePreloads]).
  final Map<String, List<String>> _wasm;

  /// The engines the build let run its wasm app (`wasmEngines`), which the
  /// module preloads decide by as the page's own scripts do.
  final DVWasmEngines _engines;

  static DVRoutePreloads parse(String? json) {
    if (json == null || json.isEmpty) return none;
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      return none;
    }
    if (decoded is! Map) return none;
    final Object? routes = decoded['routes'];
    if (routes is! Map) return none;
    final Map<String, List<(String, String)>> out =
        <String, List<(String, String)>>{};
    final Map<String, List<String>> wasmOut = <String, List<String>>{};
    for (final MapEntry<Object?, Object?> route in routes.entries) {
      final Object? pattern = route.key;
      final Object? entry = route.value;
      if (pattern is! String || entry is! Map) continue;
      final Object? wasm = entry['wasm'];
      if (wasm is List) {
        final List<String> modules = <String>[
          for (final Object? module in wasm)
            if (module is String && module.isNotEmpty) module,
        ];
        if (modules.isNotEmpty) wasmOut[pattern] = modules;
      }
      final Object? scripts = entry['scripts'];
      final Object? images = entry['images'];
      final List<(String, String)> links = <(String, String)>[
        if (scripts is List)
          for (final Object? script in scripts)
            if (script is String && script.isNotEmpty) (script, 'script'),
        if (images is List)
          for (final Object? image in images)
            // An image drawn through a variant is left out: which file a
            // visitor needs depends on their screen, which a head cannot
            // know. The static build keeps them out of its heads too.
            if (image is Map &&
                image['url'] is String &&
                (image['url'] as String).isNotEmpty &&
                image['variant'] == null)
              (image['url'] as String, image['as'] == 'image' ? 'image' : 'fetch'),
      ];
      if (links.isNotEmpty) out[pattern] = links;
    }
    return DVRoutePreloads._(
        out, wasmOut, DVWasmEngines.fromJson(decoded['wasmEngines']));
  }

  bool get isEmpty => _routes.isEmpty && _wasm.isEmpty;

  /// The `<link rel="preload">` elements for [pattern], one per line, leaving
  /// out anything [shell] already names -- the browser finds those while it
  /// parses, so a second hint is a duplicate. Empty for a route with nothing
  /// of its own.
  ///
  /// The shapes the static build writes: a part `as="script"` with no
  /// crossorigin, as its script element asks; an image `as="fetch"` with
  /// crossorigin for the bytes Flutter reads through fetch(), `as="image"`
  /// for an `<img>`. A preload asked for any other way than the request it
  /// is meant to answer is not reused, and the file downloads twice.
  String linksFor(String pattern, {String shell = ''}) {
    final List<(String, String)> links = _routes[pattern] ?? const <(String, String)>[];
    final List<String> wasm = _wasm[pattern] ?? const <String>[];
    if (links.isEmpty && wasm.isEmpty) return '';
    final Set<String> named = _namedBy(shell);
    final Set<String> seen = <String>{};
    final StringBuffer out = StringBuffer();
    for (final (String href, String kind) in links) {
      if (named.contains(href) || !seen.add(href)) continue;
      out.writeln(_preloadLink(href, kind));
    }
    final String modules = dvWasmModulePreloads(wasm, _engines);
    if (modules.isNotEmpty) out.writeln(modules);
    return out.toString();
  }
}

/// The app's own download, as a resource URL: main.dart.wasm or main.dart.js,
/// with or without the build's `?v=`. Not main.dart.mjs, a few KB that
/// arrives long before the app.
const String dvBootAppPattern = r'main\.dart\.(wasm|js)(\?|$)';

/// The renderer's download: skwasm, skwasm_heavy or either CanvasKit.
const String dvBootRendererPattern = r'(canvaskit|skwasm)[^/]*\.wasm(\?|$)';

/// A JavaScript function `dvAfterBoot(go)` that calls `go` once, when the
/// page has downloaded both the app ([dvBootAppPattern]) and its renderer
/// ([dvBootRendererPattern]).
///
/// What the first frame needs besides those two -- the fonts, the manifests,
/// a route's deferred modules -- is asked for early so it is there when the
/// app wants it, but not before them: on a slow network every byte competes,
/// and preloads sharing the line with main.dart.wasm delayed it by 10 s on
/// Slow 3G (sigmadev.digital, HTTP/1.1). Where the browser cannot report
/// downloads, `go` never runs and the app fetches everything itself, as it
/// always did.
const String dvAfterBootDownloadsDetector = 'function dvAfterBoot(go){'
    'var m=0,r=0,done=0;'
    'function seen(n){if(/$dvBootAppPattern/.test(n))m=1;'
    'if(/$dvBootRendererPattern/.test(n))r=1;'
    'if(m&&r&&!done){done=1;go()}}'
    'try{performance.getEntriesByType("resource").forEach(function(e){seen(e.name)});'
    'new PerformanceObserver(function(l){l.getEntries().forEach(function(e){seen(e.name)})})'
    '.observe({type:"resource",buffered:true})}catch(e){}}';

/// JavaScript statements that append a `<link rel="preload" as="fetch"
/// crossorigin="anonymous">` for each of [hrefs] once the app and its
/// renderer have downloaded ([dvAfterBootDownloadsDetector]). [guard], when
/// given, is an expression that must be true for anything to happen.
String dvAfterBootPreloadsBody(List<String> hrefs, {String? guard}) {
  // JSON in a script: `<` escaped so a name cannot close the element.
  final String names = jsonEncode(hrefs).replaceAll('<', '\\u003c');
  return '$dvAfterBootDownloadsDetector'
      '${guard == null ? '' : 'if(!($guard))return;'}'
      'dvAfterBoot(function(){var d=document;$names.forEach(function(h){'
      'var l=d.createElement("link");l.rel="preload";l.as="fetch";'
      'l.crossOrigin="anonymous";l.href=h;d.head.appendChild(l)})});';
}

/// The browser engines besides Chromium's that a build lets run its
/// WebAssembly app: `webkit` (Safari 26.2+ and every iOS browser on it) and
/// `gecko` (Firefox 147+). Chromium runs it whenever there is one.
///
/// flutter.js leaves both off by default; a Dartvel build turns both on
/// unless `dartvel.web.wasm` says otherwise, and writes the choice into its
/// `flutter_bootstrap.js` and its route manifest, where every script that
/// guesses the loader's pick reads it.
final class DVWasmEngines {
  const DVWasmEngines({this.webkit = true, this.gecko = true});

  /// Safari and Firefox too: a Dartvel build's default.
  static const DVWasmEngines all = DVWasmEngines();

  /// Chromium alone: what flutter.js allows by itself, and what a build
  /// from before Dartvel 3.50 did.
  static const DVWasmEngines chromiumOnly =
      DVWasmEngines(webkit: false, gecko: false);

  final bool webkit;
  final bool gecko;

  Map<String, bool> toJson() => <String, bool>{'webkit': webkit, 'gecko': gecko};

  /// [toJson] read back; anything else is [chromiumOnly].
  static DVWasmEngines fromJson(Object? json) {
    if (json is! Map) return chromiumOnly;
    return DVWasmEngines(
        webkit: json['webkit'] == true, gecko: json['gecko'] == true);
  }

  @override
  bool operator ==(Object other) =>
      other is DVWasmEngines && other.webkit == webkit && other.gecko == gecko;

  @override
  int get hashCode => Object.hash(webkit, gecko);

  @override
  String toString() => 'DVWasmEngines(webkit: $webkit, gecko: $gecko)';
}

/// flutter.js's own test for the WebAssembly features dart2wasm needs
/// (WasmGC, SIMD, js-string builtins, try_table), as Flutter 3.50.1 writes it
/// in `flutter_js/src/supports_dart2wasm.js`. A CLI test compares it with the
/// Flutter on the machine.
const String dvSupportsDart2WasmJs =
    '(WebAssembly.validate(new Uint8Array([0,97,115,109,1,0,0,0,1,5,1,95,1,120,0]))'
    '&&WebAssembly.validate(new Uint8Array([0,97,115,109,1,0,0,0,1,5,1,96,0,1,123,3,2,1,0,10,10,1,8,0,65,0,253,15,253,98,11]))'
    '&&!WebAssembly.validate(new Uint8Array([0,97,115,109,1,0,0,0,1,4,1,96,0,0,2,23,1,14,119,97,115,109,58,106,115,45,115,116,114,105,110,103,4,99,97,115,116,0,0]),{"builtins":["js-string"]})'
    '&&WebAssembly.validate(new Uint8Array([0,97,115,109,1,0,0,0,1,4,1,96,0,0,3,2,1,0,10,13,1,11,0,2,64,31,64,1,2,0,11,11,11])))';

/// A JavaScript expression, true in a WebKit browser of 26.2 or later: the
/// first Safari that runs a dart2wasm app. flutter.js has no version test
/// for WebKit, so a Dartvel build adds this one.
///
/// Safari's own `Version/`; every other iOS browser is WebKit without one,
/// and goes by the iOS version in its user agent (which Safari 26 freezes,
/// so an unknown one stays on dart2js).
const String dvWebkitWasmGateJs = '(function(u){'
    r'var m=u.match(/Version\/(\d+)(?:\.(\d+))?/)'
    r'||u.match(/OS (\d+)_(\d+)(?:_\d+)? like Mac OS X/);'
    'return !!m&&(+m[1]>26||(+m[1]==26&&+(m[2]||0)>=2))'
    '})(navigator.userAgent)';

/// A JavaScript expression, true in a browser whose loader will pick the
/// WebAssembly app of a build that allows [engines]: the loader's own
/// engine test (`navigator.vendor`), Firefox's version gate (147, which
/// flutter.js applies itself), [dvWebkitWasmGateJs], and
/// [dvSupportsDart2WasmJs]. Never throws.
String dvWasmAppRunsHereJs(DVWasmEngines engines) => '(function(){try{'
    'var n=navigator,u=n.userAgent,m;'
    'if(n.vendor==="Google Inc."||u.indexOf("Edg/")>=0){}'
    'else if(n.vendor==="Apple Computer, Inc."){'
    '${engines.webkit ? 'if(!$dvWebkitWasmGateJs)return false' : 'return false'}}'
    'else if(n.vendor===""&&u.indexOf("Firefox")>=0){'
    '${engines.gecko ? r'm=u.match(/firefox\/(\d+)/i);if(!m||+m[1]<147)return false' : 'return false'}}'
    'else return false;'
    'return $dvSupportsDart2WasmJs}catch(e){return false}})()';

/// A script that preloads [modules] -- a route's deferred
/// `main.dart_module<N>.wasm` files -- in a browser that will run the
/// WebAssembly app of a build that allows [engines], and does nothing in any
/// other. Empty for no modules.
///
/// The decision is the one the splash makes for main.dart.wasm
/// ([dvWasmAppRunsHereJs]): a browser running dart2js would download every
/// module for nothing. Each is fetched as the module loader
/// fetches it -- fetch(), anonymous CORS -- or the browser would not hand the
/// preload over and download it twice; and only once main.dart.wasm and the
/// renderer are in ([dvAfterBootDownloadsDetector]), so they keep the network
/// first. Without this a route's modules were asked for only once
/// main.dart.wasm had run, in waves of round trips.
String dvWasmModulePreloads(List<String> modules, DVWasmEngines engines) {
  if (modules.isEmpty) return '';
  return '<script>(function(){var w=${dvWasmAppRunsHereJs(engines)};'
      '${dvAfterBootPreloadsBody(modules, guard: 'w')}'
      '})();</script>';
}

String _preloadLink(String href, String as) {
  final String h = const HtmlEscape(HtmlEscapeMode.attribute).convert(href);
  return switch (as) {
    'script' => '<link rel="preload" href="$h" as="script">',
    'image' => '<link rel="preload" href="$h" as="image">',
    _ => '<link rel="preload" href="$h" as="fetch" crossorigin="anonymous">',
  };
}

/// Every address [html] names itself: `src`, `href` and CSS `url(...)`.
Set<String> _namedBy(String html) => <String>{
      for (final RegExpMatch m
          in RegExp(r'''\b(?:src|href)\s*=\s*["']([^"']+)["']''').allMatches(html))
        m.group(1)!,
      for (final RegExpMatch m
          in RegExp(r'''url\(\s*["']?([^"')]+?)["']?\s*\)''').allMatches(html))
        m.group(1)!,
    };

/// [page] with [links] at the end of its head. Unchanged when there is
/// nothing to add or no head to add it to.
String dvWithPreloads(String page, String links) {
  if (links.isEmpty) return page;
  final int close = page.indexOf('</head>');
  if (close < 0) return page;
  return '${page.substring(0, close)}$links${page.substring(close)}';
}

/// The page for [path] as three writes, the first of them before the data --
/// `dartvel.web.server.streaming: shell`.
///
/// 1. The head as no render changes it -- base, charset, every preload, the
///    splash, a preload for each script the body loads -- and [preloads], the
///    route's own parts and images, sent at once.
/// 2. What the data writes into the head -- title, description, canonical,
///    Open Graph, structured data, the icon -- and `</head>`, once [resolving]
///    has.
/// 3. The body.
///
/// The first part is identical in every render of the shell ([dvHeadParts]
/// is the rule), so the browser assembles exactly the page that was
/// rendered, with the head's elements in a different order. [preloads]
/// depend on the route alone, never on the data, which is what lets them go
/// first.
///
/// 200 is on the wire before the data exists, so a record that turns out
/// hidden or unauthorized, or data that could not be fetched, is sent as the
/// page with none of the data and `noindex` -- a soft 404, which is the
/// price of this mode. [refusedTitle] is the title such a page wears.
///
/// [resolving] is started by the caller before this returns, so the query
/// runs while the head is on its way; its failure is caught here at once, so
/// it is never an unhandled error.
///
/// Null when the shell has no head to split, and the caller falls back to
/// waiting for the data. One function for both servers -- the deployed one
/// and `dartvel dev --release` -- because two copies of this drifted once already.
Stream<String>? dvShellFirstChunks({
  required String shell,
  required String path,
  required String title,
  required Future<DVPageData?> resolving,
  List<String> text = const <String>[],
  String? refusedTitle,
  String? siteUrl,
  String? siteName,
  String? description,
  String? image,
  String preloads = '',
  DVRoutePage? routePage,
}) {
  final DVHeadParts? early = dvHeadParts(
    dvRenderRoute(shell: shell, path: path, title: '', siteUrl: siteUrl, siteName: siteName),
  );
  if (early == null) return null;

  // Handled here rather than where it is awaited: the stream below does not
  // run until it is listened to, and an error with no handler by then is an
  // unhandled one.
  final Future<(DVPageData?, bool)> outcome = resolving.then(
    (DVPageData? data) => (data, false),
    onError: (Object _, StackTrace __) => (null, true),
  );

  Stream<String> chunks() async* {
    yield '${early.opening}${early.fixed}${_bodyScriptPreloads(early)}$preloads';

    final (DVPageData? data, bool failed) = await outcome;
    final bool refused = data != null && data.visibility != DVPageVisibility.public;
    final String page = await dvWithDocumentForms(!refused && (data?.hasForm ?? false), path, () => refused
        // None of the data, as the refusal would have shown: it describes a
        // page the reader is not being shown.
        ? dvRenderRoute(shell: shell, path: path, title: refusedTitle ?? title, siteUrl: siteUrl, siteName: siteName)
        : data == null
            ? dvRenderRoute(shell: shell, path: path, title: title, text: text, siteUrl: siteUrl, siteName: siteName, description: description, image: image)
            // Unminified: the early head was cut from an unminified render,
            // and the two are compared line by line.
            : dvRenderPage(shell: shell, path: path, data: data, siteUrl: siteUrl, siteName: siteName, description: description, image: image, route: routePage, minify: false));
    final DVHeadParts late = dvHeadParts(page) ?? early;
    // 200 is already on the wire, so a record that cannot be shown -- or data
    // that could not be fetched -- is kept out of an index this way instead.
    final String noindex = refused || failed ? '<meta name="robots" content="noindex">\n' : '';
    const String close = '</head>';
    yield '$noindex${late.written}$close';
    yield late.rest.startsWith(close) ? late.rest.substring(close.length) : late.rest;
  }

  return chunks();
}

/// A preload for each script the page's body loads, for the part of the head
/// sent early.
///
/// Flutter's template loads flutter_bootstrap.js from the body, and the body
/// is the last thing to go out -- after the data. A preload in the early head
/// has the browser fetch it while the server queries. As `script` and with no
/// crossorigin, which is how the script element asks for it: a preload is
/// only used by a request made the same way. Module scripts are left to the
/// body, since a module is not a classic script and preloading it as one
/// fetches it twice.
String _bodyScriptPreloads(DVHeadParts parts) {
  final StringBuffer out = StringBuffer();
  final Set<String> seen = <String>{};
  for (final RegExpMatch tag in RegExp(r'<script\b[^>]*>', caseSensitive: false).allMatches(parts.rest)) {
    final String element = tag.group(0)!;
    if (RegExp(r'''type\s*=\s*["']module["']''', caseSensitive: false).hasMatch(element)) continue;
    final RegExpMatch? src = RegExp(r'''\bsrc\s*=\s*"([^"]+)"''').firstMatch(element);
    if (src == null) continue;
    final String href = src.group(1)!;
    if (!seen.add(href) || parts.fixed.contains('href="$href"')) continue;
    out.write('<link rel="preload" href="$href" as="script">\n');
  }
  return out.toString();
}

/// [html] wearing [href] as its icon, replacing whatever the shell declared.
///
/// Replacing rather than appending: two `<link rel="icon">` tags leave the
/// browser to choose, and which one it chooses is not something the page gets
/// to decide. A null [href] leaves the document alone, so a page that named
/// no icon keeps the application's instead of losing it.
///
/// Here rather than in each renderer because both of them do this -- the web
/// server per request, the static build once per page -- and a second copy of
/// the rule is a second place for the two to disagree about what a page
/// wears.
String dvApplyFavicon(String html, String? href) {
  if (href == null || href.isEmpty) return html;
  final String escaped =
      const HtmlEscape(HtmlEscapeMode.attribute).convert(href);
  final RegExp icon = RegExp(r'<link[^>]*rel="(?:shortcut )?icon"[^>]*>');
  return icon.hasMatch(html)
      ? html.replaceAll(icon, '<link rel="icon" href="$escaped">')
      : html.replaceFirst(
          '</head>', '<link rel="icon" href="$escaped">\n</head>');
}

/// [html] with the page's structured data and favicon in its head. Marked,
/// so rendering the same page again replaces rather than adds.
String dvApplyPageExtras(String html, DVPageData data) {
  var out = html.replaceAll(RegExp(r'<!--dv:ld-->.*?<!--/dv:ld-->\n?', dotAll: true), '');
  out = dvApplyFavicon(out, data.favicon);
  final Map<String, Object?>? ld = data.structuredData;
  if (ld != null) {
    // `</` cannot appear inside the script: a value of `</script>` would
    // end it, so the slash is escaped the way JSON allows.
    final String json = jsonEncode(ld).replaceAll('</', r'<\/');
    out = out.replaceFirst('</head>', '<!--dv:ld--><script type="application/ld+json">$json</script><!--/dv:ld-->\n</head>');
  }
  return out;
}

class _Kept {
  const _Kept(this.data, this.at);
  final DVPageData? data;
  final DateTime at;

  Map<String, Object?> toJson() => <String, Object?>{
        'at': at.toUtc().toIso8601String(),
        'data': data?.toJson(),
      };

  static _Kept fromJson(Map<String, Object?> json) {
    final DateTime? at = DateTime.tryParse('${json['at']}');
    if (at == null) throw const FormatException('a kept page does not say when it was kept');
    final Object? data = json['data'];
    return _Kept(data is Map ? DVPageData.fromJson(data.cast<String, Object?>()) : null, at);
  }
}

/// The kept pages the modes work on: one per path, with when it was kept.
///
/// In this process by default. Given a [shared] store -- any DVCacheAdapter,
/// so redis on a deployment that has one -- the pages go there instead, and
/// the next server serves what this one kept rather than resolving every
/// page for itself. A page is fresh for [ttl] and servable stale for
/// [staleFor] after that; past both it is gone rather than served as a page
/// from an hour ago.
class DVPageDataCache {
  DVPageDataCache({
    this.ttl = const Duration(seconds: 60),
    Duration? staleFor,
    DateTime Function()? now,
    this.shared,
    this.prefix = 'dv:page:',
  })  : staleFor = staleFor ?? ttl,
        _now = now ?? DateTime.now;

  final Duration ttl;

  /// How long past [ttl] a page may still be served while it is refreshed.
  final Duration staleFor;

  /// Where the pages are kept, when they are not kept in this process.
  final DVCacheAdapter? shared;

  /// What the shared store's keys begin with, so pages cannot collide with
  /// whatever else the application keeps there.
  final String prefix;

  final DateTime Function() _now;
  final Map<String, _Kept> _kept = <String, _Kept>{};

  /// Paths this process is already refreshing, so one server does not ask
  /// the database twice for the same stale page. Two servers may each
  /// refresh once, which costs one query and no correctness.
  final Set<String> _refreshing = <String>{};

  /// What a kept page is filed under: the tenant it was resolved for, then
  /// the path.
  ///
  /// The path alone was the key, and under the subdomain source
  /// `acme.example.com/orders` and `globex.example.com/orders` are the same
  /// path. So the first tenant to ask filled the entry and every other
  /// tenant was handed that tenant's title, description, structured data and
  /// crawler text until the ttl ran out. Nothing about the response looked
  /// wrong, which is why it needed no attacker: two customers on one server
  /// was enough.
  ///
  /// The tenant goes first so a shared store's keys sort by tenant, and the
  /// separator cannot be mistaken for part of a path, which always begins
  /// with a slash.
  ///
  /// The query is part of the key: /search?q=a and /search?q=b are different
  /// pages, and keyed on the path alone the first one asked answered both.
  String _keyFor(DVPageRequest request) {
    final String key = '${const DVTenants().currentTenant}|${request.path}';
    if (request.query.isEmpty) return key;
    final List<String> names = request.query.keys.toList()..sort();
    return '$key?${Uri(queryParameters: <String, String>{for (final String name in names) name: request.query[name]!}).query}';
  }

  /// The data for [request] by [mode]: resolved, kept, served stale, or not
  /// asked for at all.
  Future<DVPageData?> resolve(DVPageRequest request, DVPageDataResolver resolver, DVPageDataMode mode) async {
    if (mode == DVPageDataMode.defer) return null;
    if (mode == DVPageDataMode.await_) return resolver(request);
    // A draft shown through a preview link is never kept, and a page kept
    // from before is not the preview.
    if (DVRecordPreview.active) return resolver(request);

    final String key = _keyFor(request);
    final _Kept? have = await _read(key);
    if (have != null && _now().difference(have.at) <= ttl) return have.data;
    if (mode == DVPageDataMode.staleWhileRevalidate && have != null) {
      if (_refreshing.add(key)) {
        unawaited(Future<DVPageData?>.value(resolver(request)).then((DVPageData? data) async {
          await _write(key, data);
        }).whenComplete(() => _refreshing.remove(key)));
      }
      return have.data;
    }
    final DVPageData? data = await resolver(request);
    await _write(key, data);
    return data;
  }

  /// The kept page for [key], or null when there is none, when it is too
  /// old even to be stale, or when what is there is not a page.
  Future<_Kept?> _read(String key) async {
    final DVCacheAdapter? store = shared;
    _Kept? kept;
    if (store == null) {
      kept = _kept[key];
    } else {
      final Object? raw = await store.read('$prefix$key');
      if (raw == null) return null;
      try {
        final Object? decoded = jsonDecode('$raw');
        if (decoded is! Map) return null;
        kept = _Kept.fromJson(decoded.cast<String, Object?>());
      } on FormatException {
        // Something else is under this key. Ignored rather than served.
        return null;
      }
    }
    if (kept == null) return null;
    return _now().difference(kept.at) > ttl + staleFor ? null : kept;
  }

  Future<void> _write(String key, DVPageData? data) async {
    final _Kept kept = _Kept(data, _now());
    final DVCacheAdapter? store = shared;
    if (store == null) {
      _kept[key] = kept;
      return;
    }
    // Kept past the ttl so it can be served stale while it is refreshed;
    // an entry that expired on the ttl would leave nothing to serve.
    //
    // A lifetime of nothing is a page that cannot be kept, and a store is
    // entitled to refuse one -- Redis answers "invalid expire time" -- so
    // it is not written rather than written wrong.
    final Duration lifetime = ttl + staleFor;
    if (lifetime <= Duration.zero) return;
    await store.write('$prefix$key', jsonEncode(kept.toJson()), lifetime);
  }

  void clear() {
    _kept.clear();
    _refreshing.clear();
  }
}

/// What a generated model's public page is made from: where its rows are
/// and which fields carry the title, the content, the image and whether the
/// row is published. Pure data, so the backend -- which cannot import the
/// generated model class, a Flutter widget being part of it -- can render
/// the page from a row.
class DVModelPageSpec {
  const DVModelPageSpec({
    required this.model,
    required this.route,
    required this.param,
    required this.table,
    required this.keyField,
    this.titleField,
    this.contentFields = const <String>[],
    this.imageField,
    this.publishedField,
    this.schemaType,
    this.favicon,
    this.protectedFields = const <String>{},
    this.personal = false,
    this.viewPolicy = false,
    this.access,
  });

  /// Who may do what to the model's records, as `@DVModel(access: ...)`
  /// declares it, or null. Its `view` rule decides who has a page where no
  /// view policy does, as it decides over GraphQL and the data API.
  final DVModelAccess? access;

  /// The fields no page data is ever made from: the model's
  /// `@DVModel.sensitiveField()`s and the fields naming its privacy subject.
  ///
  /// Page data is what the head, the structured data, the crawler text and
  /// the static build are made from, and it is cached per path and served to
  /// everyone. So these stay out of it even for a viewer the model's
  /// `viewSensitive` policy admits: that viewer sees them on the rendered
  /// page, never in a document the next reader is handed. Applied here as
  /// well as by the generator, so a spec that names one as the title, the
  /// content or the image still does not publish it.
  final Set<String> protectedFields;

  /// Whether a row is its own privacy subject (`subject: DVSubject.self`):
  /// every field is the person's, so no page data is made from one at all.
  final bool personal;

  /// Whether the application declares a `view` policy for this model, found
  /// by the generator in its `@DVPolicy` classes -- including those only the
  /// client can load. A server that has not registered it refuses rather
  /// than read the model as having no policy.
  final bool viewPolicy;

  final String model;
  final String route;
  final String param;
  final String table;
  final String keyField;
  final String? titleField;
  final List<String> contentFields;
  final String? imageField;

  /// The favicon this model's pages wear, or null for the application's.
  ///
  /// A path, not a derivative of the featured image. The specification asks
  /// for a resized, content-hashed one of those as well, and that is named
  /// as absent rather than half-built: an unresized photograph served as a
  /// 32-pixel icon is several hundred kilobytes on every page, which is
  /// worse than the shell favicon it would replace.
  ///
  /// A module's models are generated from the module's own project, so the
  /// value here is already the module's when a module declared one. The
  /// specification's three fallbacks -- model, module, application -- are
  /// this and then the application's.
  final String? favicon;
  final String? publishedField;

  /// The schema.org type the page is, from `@DVModel(schemaType:)`. Null is
  /// `Thing`: honestly general beats a guess from the model's name, which a
  /// search engine would act on.
  final String? schemaType;
}

/// The page data a model row is: the title field, the longest content
/// field as description and text, the image, and structured data naming
/// the record; hidden when the published field says so.
DVPageData dvModelPageData(
  DVModelPageSpec spec,
  Map<String, Object?> row, {
  String? applicationFavicon,
}) {
  // A person's row, or one that is not published, is answered exactly as a
  // row that is not there: the same data, so nothing about the response says
  // which of the three it was.
  if (spec.personal) return dvModelPageNotFound(spec);
  final Object? published = spec.publishedField == null ? true : row[spec.publishedField];
  final bool visible = published == true || published == 1 || '$published'.toLowerCase() == 'true';
  if (!visible) return dvModelPageNotFound(spec);

  // Read through this rather than the row, so a protected field cannot be
  // reached from any of the places below whatever the spec names.
  String? text(String? field) {
    if (field == null || spec.protectedFields.contains(field)) return null;
    final Object? value = row[field];
    if (value == null) return null;
    final String s = '$value'.trim();
    return s.isEmpty ? null : s;
  }

  final String title = text(spec.titleField) ?? text(spec.keyField) ?? spec.model;
  String? content;
  for (final String field in spec.contentFields) {
    final String? candidate = text(field);
    if (candidate != null && (content == null || candidate.length > content.length)) content = candidate;
  }
  final String? image = text(spec.imageField);
  return DVPageData(
    title: title,
    description: content,
    image: image,
    // Never the featured image. This field was declared, emitted by the head
    // writer, and set by nothing at all, so every model page wore the
    // shell's icon -- and filling it with the featured image would have been
    // worse than leaving it: a photograph at 32 pixels is the whole
    // photograph, downloaded on every page.
    favicon: spec.favicon ?? applicationFavicon,
    text: <String>[title, if (content != null && content != title) content],
    structuredData: <String, Object?>{
      '@context': 'https://schema.org',
      '@type': spec.schemaType ?? 'Thing',
      'name': title,
      if (content != null) 'description': content,
      if (image != null) 'image': image,
    },
    visibility: DVPageVisibility.public,
  );
}

typedef DVPageQuery = Future<List<Map<String, Object?>>> Function(String sql, List<Object?> params);

/// What a model page answers for a record that is not there -- and, so
/// nothing distinguishes them, for one that is refused, unpublished or a
/// person's: a hidden page, which the servers send as a 404 with none of the
/// data, never a 403.
DVPageData dvModelPageNotFound(DVModelPageSpec spec) =>
    DVPageData(title: spec.model, visibility: DVPageVisibility.hidden);

/// A resolver over [specs]: the request's pattern names the model, the
/// parameter names the row, [query] reads it. A row that is not there is a
/// hidden page; a pattern no spec owns is nobody's, null.
///
/// The model's view policy is asked as nobody, whoever sent the request.
/// What this resolves is the head, the structured data and the crawler text,
/// and it is kept per path and handed to every reader after this one -- so
/// resolving it as a signed-in reader would serve their view of the record
/// to everybody. A reader the policy admits sees the record on the page the
/// client renders; the server's document describes what anybody may see.
DVPageDataResolver dvModelPageResolver(
  List<DVModelPageSpec> specs,
  DVPageQuery query, {
  String? applicationFavicon,
}) {
  final ownedSpecs = List<DVModelPageSpec>.unmodifiable(specs);
  final DVPageDataResolver resolver = (DVPageRequest request) async {
    for (final DVModelPageSpec spec in ownedSpecs) {
      if (spec.route != request.pattern) continue;
      final String? key = request.params[spec.param];
      if (key == null) return null;
      // Not even read: nothing of a person's row is ever page data.
      if (spec.personal) return dvModelPageNotFound(spec);
      // Resolved here rather than stored in the spec. Under
      // schemaPerTenant the table name depends on which tenant is asking,
      // and the spec list is built once for the process -- so a resolved
      // name in it would be the first tenant's answer served to everybody.
      final List<Map<String, Object?>> rows = await query(
        'SELECT * FROM ${dvTenantTable(spec.table)} '
        'WHERE ${spec.keyField} = ?',
        <Object?>[key],
      );
      if (rows.isEmpty) return dvModelPageNotFound(spec);
      final Map<String, Object?> row = rows.first;
      if (!await const DVModelPageAccess().mayView(
        spec.model,
        null,
        row,
        personal: spec.personal,
        declaredViewPolicy: spec.viewPolicy,
        access: spec.access,
      )) {
        return dvModelPageNotFound(spec);
      }
      return dvModelPageData(
        spec,
        row,
        applicationFavicon: applicationFavicon,
      );
    }
    return null;
  };
  _modelResolverPatterns[resolver] = {for (final spec in ownedSpecs) spec.route};
  return resolver;
}

final Expando<Set<String>> _modelResolverPatterns = Expando();

/// A resolver answering the routes in [routes] with the application's own
/// functions, and every other route with [fallback] (the generated model
/// pages).
///
/// An ordinary page -- a dashboard, a listing, a day's report -- has data no
/// model page describes, and its server-rendered document should carry that
/// data rather than the text captured at build time. The application names
/// the route pattern and how to resolve it; a matched route belongs to its
/// function, a null answer included. The function reads whatever it reads
/// and is not authentication: a private page still needs its guard, its
/// policy, or a boundary in front of the server.
DVPageDataResolver dvRoutePageResolver(
  Map<String, DVPageDataResolver> routes, {
  DVPageDataResolver? fallback,
}) {
  final Map<String, DVPageDataResolver> owned = Map<String, DVPageDataResolver>.unmodifiable(routes);
  final DVPageDataResolver resolver = (DVPageRequest request) async {
    final DVPageDataResolver? own = owned[request.pattern];
    if (own != null) return own(request);
    return fallback == null ? null : await fallback(request);
  };
  // Static unless a route here or in the fallback reads data, so the server
  // keeps answering every other page from what the build captured.
  final Set<String>? fallbackPatterns = fallback == null ? <String>{} : _modelResolverPatterns[fallback];
  if (fallbackPatterns != null) {
    _modelResolverPatterns[resolver] = <String>{...owned.keys, ...fallbackPatterns};
  }
  return resolver;
}

/// Framework proof: this generated resolver cannot read data for this pattern.
bool dvPageResolverIsStatic(DVPageDataResolver? resolver, String? pattern) =>
    resolver == null ||
    (pattern != null &&
        _modelResolverPatterns[resolver] != null &&
        !_modelResolverPatterns[resolver]!.contains(pattern));

/// Where a signed-out request for a guarded route is sent: the sign-in page
/// at [signIn], carrying [from] -- the path and query it asked for -- so the
/// sign-in returns there, exactly as the client's gate builds it.
String dvSignInLocation(String signIn, String from) =>
    Uri(path: signIn, queryParameters: <String, String>{'from': from}).toString();

/// What each status a redirect may answer with is called, in Studio and in
/// its CSV.
const Map<int, String> dvRedirectKinds = <int, String>{
  301: 'Moved for good (301)',
  302: 'Moved for now (302)',
  307: 'Moved for now, form kept (307)',
  308: 'Moved for good, form kept (308)',
  410: 'Gone (410)',
};

/// A redirect: an address of the site, where it now sends a visitor and with
/// which status.
///
/// One type from pubspec.yaml to the manifest to the answer: [dvParseRedirects]
/// makes it at build time, [toJson] writes it into the manifest and
/// [dvConfiguredRedirect] reads it back on request. Studio keeps more in the
/// application's database (`DVStoredRedirects`), as the same entries, laid
/// over the declared ones in one map: a stored redirect for the same address
/// wins, and is marked [stored].
final class DVConfiguredRedirect {
  const DVConfiguredRedirect(this.to, [this.status = 301])
      : from = '',
        note = null,
        hits = 0,
        lastHitAt = null,
        createdBy = null,
        createdAt = null,
        updatedAt = null,
        stored = false;

  /// One with everything an entry can carry, as [dvConfiguredRedirect] reads it.
  const DVConfiguredRedirect.entry(
    this.to,
    this.status, {
    required this.from,
    this.note,
    this.hits = 0,
    this.lastHitAt,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
    this.stored = false,
  });

  /// One kept in Studio rather than declared in the build.
  const DVConfiguredRedirect.stored({
    required this.from,
    required this.to,
    required this.status,
    this.note,
    this.hits = 0,
    this.lastHitAt,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
  }) : stored = true;

  /// Where it sends the visitor: a path of this site, or an http(s) URL.
  /// Empty for a [gone] address.
  final String to;

  /// 301, 302, 307, 308, or 410 for an address that is gone.
  final int status;

  /// The address it answers, exactly as requested: trailing slash and all.
  /// Empty where the map's key says it.
  final String from;

  /// Why it is there, in the words of whoever added it in Studio.
  final String? note;

  /// How many visits a stored redirect has answered, as of the last batch
  /// written.
  final int hits;

  /// When it last answered one, ISO 8601 UTC.
  final String? lastHitAt;

  /// The account that added it in Studio.
  final String? createdBy;
  final String? createdAt;
  final String? updatedAt;

  /// Whether Studio keeps it, rather than `dartvel.redirects`.
  final bool stored;

  /// Whether the address is gone (410) rather than moved.
  bool get gone => status == 410;

  /// What Studio calls its status.
  String get kind => dvRedirectKinds[status] ?? 'Status $status';

  /// The entry under the source path in a `redirects` map: the manifest's
  /// (`{'to', 'status'}` for a declared one), or the layered map, where a
  /// stored one carries its Studio details and `'source': 'studio'`.
  Map<String, Object?> toJson() => <String, Object?>{
        'to': to,
        'status': status,
        'note': ?note,
        if (hits != 0) 'hits': hits,
        'lastHitAt': ?lastHitAt,
        'createdBy': ?createdBy,
        'createdAt': ?createdAt,
        'updatedAt': ?updatedAt,
        if (stored) 'source': 'studio',
      };
}

/// `dartvel.redirects` from pubspec: `from: to`, or `from: {to: ..., status: 302}`.
///
/// A source is a path on this site; a target is a path or an http(s) URL; the
/// status one of 301, 302, 307 or 308. Anything else is reported in [problems]
/// and left out, never guessed at.
Map<String, DVConfiguredRedirect> dvParseRedirects(Object? section, List<String> problems) {
  final Map<String, DVConfiguredRedirect> out = <String, DVConfiguredRedirect>{};
  if (section == null) return out;
  if (section is! Map) {
    problems.add('dartvel.redirects must be a map of path: target.');
    return out;
  }
  for (final MapEntry<Object?, Object?> e in section.entries) {
    final String from = '${e.key}';
    final Object? value = e.value;
    final String? to = value is String ? value : (value is Map && value['to'] is String ? value['to']! as String : null);
    final Object? statusRaw = value is Map ? value['status'] : null;
    final int status = statusRaw is int ? statusRaw : 301;
    if (!from.startsWith('/')) {
      problems.add('dartvel.redirects: "$from" must be a path starting with /.');
      continue;
    }
    if (to == null || !(to.startsWith('/') || to.startsWith('https://') || to.startsWith('http://'))) {
      problems.add('dartvel.redirects: "$from" needs a target that is a path or an http(s) URL.');
      continue;
    }
    if (to == from) {
      problems.add('dartvel.redirects: "$from" redirects to itself.');
      continue;
    }
    if (!const <int>{301, 302, 307, 308}.contains(status)) {
      problems.add('dartvel.redirects: "$from" has status $status; use 301, 302, 307 or 308.');
      continue;
    }
    out[from] = DVConfiguredRedirect(to, status);
  }
  return out;
}

/// The redirect declared for [rawPath] in a `redirects` map -- a web-server
/// manifest's, or that map with the ones Studio keeps laid over it -- or
/// null.
///
/// Matched against the path exactly as requested, trailing slash included, so
/// `/downloads` -> `/downloads/` can never answer its own target and loop.
/// An entry with status 410 needs no `to`: the address is gone.
DVConfiguredRedirect? dvConfiguredRedirect(Object? redirects, String rawPath) {
  if (redirects is! Map) return null;
  final Object? entry = redirects[rawPath];
  if (entry is! Map) return null;
  final Object? to = entry['to'];
  final Object? status = entry['status'];
  final int code = status is num ? status.toInt() : int.tryParse('${status ?? ''}') ?? 301;
  if (code != 410 && (to is! String || to.isEmpty)) return null;
  String? text(Object? value) => value == null || '$value'.isEmpty ? null : '$value';
  final Object? hits = entry['hits'];
  return DVConfiguredRedirect.entry(
    code == 410 ? '' : to! as String,
    code,
    from: rawPath,
    note: text(entry['note']),
    hits: hits is num ? hits.toInt() : int.tryParse('${hits ?? ''}') ?? 0,
    lastHitAt: text(entry['lastHitAt']),
    createdBy: text(entry['createdBy']),
    createdAt: text(entry['createdAt']),
    updatedAt: text(entry['updatedAt']),
    stored: entry['source'] == 'studio',
  );
}

/// Every redirect in a `redirects` map, by address.
Map<String, DVConfiguredRedirect> dvConfiguredRedirects(Object? redirects) => <String, DVConfiguredRedirect>{
      if (redirects is Map)
        for (final Object? from in redirects.keys)
          if (dvConfiguredRedirect(redirects, '$from') case final DVConfiguredRedirect redirect) '$from': redirect,
    };

/// Where a redirect answered for a request with [query] sends it: [to], with
/// the request's query carried over.
///
/// When [to] has a query of its own, its parameters are defaults: one the
/// request also names takes the request's value in place, and the request's
/// other parameters follow. A short link that tags its target
/// (`/w/store` -> `/product/store?utm_source=whatsapp`) so keeps an ad's own
/// `utm_*` and `fbclid` when the ad links to it. Values pass through as they
/// were encoded, and a fragment on [to] stays last.
///
/// One rule for every redirect a Dartvel server answers -- `dartvel.redirects`
/// and the `dartvel.hosts` entries that only redirect -- in the deployed
/// server and in `dartvel dev --release`'s preview alike. Each used to spell
/// it out inline, and the preview's dartvel.redirects did not carry the query
/// at all: `/old?ref=mail` reached `/new?ref=mail` in production and `/new`
/// in the preview.
String dvRedirectLocation(String to, String query) {
  if (query.isEmpty) return to;
  final int hashAt = to.indexOf('#');
  final String fragment = hashAt < 0 ? '' : to.substring(hashAt);
  final String withoutFragment = hashAt < 0 ? to : to.substring(0, hashAt);
  final int questionAt = withoutFragment.indexOf('?');
  if (questionAt < 0) return '$withoutFragment?$query$fragment';
  final String path = withoutFragment.substring(0, questionAt);
  final List<String> targetPairs = _queryPairs(withoutFragment.substring(questionAt + 1));
  final List<String> requestPairs = _queryPairs(query);
  final Map<String, String> requestByName = <String, String>{
    for (final String pair in requestPairs) _queryPairName(pair): pair,
  };
  final Set<String> placed = <String>{};
  final List<String> merged = <String>[];
  for (final String pair in targetPairs) {
    final String name = _queryPairName(pair);
    final String? fromRequest = requestByName[name];
    if (fromRequest == null) {
      merged.add(pair);
    } else if (placed.add(name)) {
      merged.add(fromRequest);
    }
  }
  for (final String pair in requestPairs) {
    if (!placed.contains(_queryPairName(pair))) merged.add(pair);
  }
  return '$path?${merged.join('&')}$fragment';
}

List<String> _queryPairs(String query) =>
    query.split('&').where((String pair) => pair.isNotEmpty).toList();

String _queryPairName(String pair) {
  final int equalsAt = pair.indexOf('=');
  return equalsAt < 0 ? pair : pair.substring(0, equalsAt);
}

/// The HTTP status a page's redirect is sent with.
enum DVRedirectStatus {
  /// 301: moved for good; browsers and crawlers keep the new address. A
  /// form posted to it may arrive as a GET.
  movedPermanently(301),

  /// 302: somewhere else this time. The default.
  temporary(302),

  /// 303: see the other page, with a GET (after a form).
  seeOther(303),

  /// 307: somewhere else this time, with the same method and body.
  temporaryKeepMethod(307),

  /// 308: moved for good, with the same method and body.
  permanent(308);

  const DVRedirectStatus(this.code);

  /// The status code sent.
  final int code;

  /// Whether a browser may keep the redirect: 301 and 308.
  bool get isPermanent => code == 301 || code == 308;
}

/// Where a page's answer sends the browser: [to], a path of this
/// application with its query, with [status].
class DVPageRedirect {
  const DVPageRedirect(this.to, this.status);

  final String to;
  final DVRedirectStatus status;
}

/// [html] -- a document the server writes by hand, with no paint snapshot to
/// place box by box -- in the app's look, when [shell] is SSR-first and
/// carries the theme the build worked out from the pages it captured
/// ([dvSsrFirstTheme]): a parameterised route's data document, and every
/// Studio screen, which has no document or look of its own. Unchanged
/// otherwise, and when there is nothing to show.
///
/// [layout] names a layout of the document's own in place of the reading
/// column measured from the application's pages: `window` (Studio) fills
/// the window beside a `data-dv-rail` and centres a short column without
/// one, as the app lays those screens out.
String dvInSsrFirstTheme(String shell, String html, {String? layout}) =>
    html.trim().isNotEmpty && dvIsSsrFirst(shell) && dvHasSsrFirstTheme(shell)
        ? '<div class="$dvSsrThemeClass"'
            '${layout == null ? '' : ' data-dv-layout="$layout"'}>$html</div>'
        : html;
