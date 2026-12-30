/// A route's own page: the shell with that page's head, structured data,
/// icon and crawler-visible document, minified.
///
/// One function for both ways a Dartvel site is served. `dartvel build web`
/// calls [dvRenderRoutePage] for every route at build time and writes the
/// result; the web-server binary calls the same function for each request,
/// with the same inputs the build wrote into its manifest. A second path was
/// how the served pages lost the captured links, headings and code blocks
/// and went out unminified while the static build kept them.
library;

import 'dart:convert';

import 'document_slots.dart' show dvBodyEndInsertionPoint;
import 'minify.dart';
import 'module_marks.dart' show dvSwitchedOffModuleIds, dvWithOffModulesMarked, dvWithoutSwitchedOffModules;
import 'page_data.dart' show dvApplyFavicon;
import 'capture_data.dart';
import 'page_text.dart';
import 'seo_head.dart';
import 'structured_data.dart';
import 'page_rows.dart' show dvAlignCaptureData;

/// The absolute URL for a route.
String dvStaticCanonical(String siteUrl, String route) {
  final base = siteUrl.replaceAll(RegExp(r'/+$'), '');
  final trimmed = route.replaceAll(RegExp(r'/+$'), '');
  return trimmed.isEmpty ? base : '$base$trimmed';
}

/// A route's own HTML: the app shell with this page's head tags and, where
/// prerendering captured it, this page's text.
String dvStaticPage({
  required String shell,
  required String route,
  required String title,
  String? description,
  String? content,
  String? siteUrl,
  String? image,
  int? imageWidth,
  int? imageHeight,
  String? siteName,
  Map<String, String> alternates = const <String, String>{},
  String? defaultAlternate,
  String? favicon,
  String? schemaType,
  String? robots,
  Map<String, Object?>? structuredData,
}) {
  final canonical =
      siteUrl == null ? null : dvStaticCanonical(siteUrl, route);

  // What the page *is*, which OpenGraph cannot say: og:type is "website" for
  // every page on every site. This is what produces a site name in a result
  // and a breadcrumb trail under a link.
  //
  // Folded into the one head application rather than applied after it.
  // dvSeoApply writes into a marked region, so a second call replaces the
  // first call's tags -- which took the title and the canonical with it.
  // The page's own JSON-LD when its data has one, in the same place as the
  // generated block it replaces. `</` is escaped the way JSON allows, so a
  // value of `</script>` cannot end the script.
  final String jsonLd = structuredData != null
      ? dvJsonLdScript(structuredData, indent: false)
      : dvStructuredData(
    route: route,
    title: title,
    siteName: siteName ?? title,
    description: description,
    siteUrl: siteUrl,
    image: dvAbsoluteAsset(image, siteUrl),
    schemaType: schemaType,
  );

  var html = dvSeoApply(
    shell,
    dvSeoHead(
      title: title,
      description: description,
      // Its own URL, not the site root. Every page canonicalising to `/` tells
      // a crawler they are the same page, which is worse than no canonical.
      siteUrl: canonical,
      // Resolved against the site root here, because dvSeoHead resolves a
      // relative image against whatever it is given as siteUrl -- and that is
      // the page's canonical URL, which is what the canonical link and og:url
      // need. Passing both through one argument put the route into the image:
      // /docs asked for https://example.com/docs/icons/Icon-512.png, which
      // does not exist. A broken og:image is invisible until someone shares
      // the link.
      image: dvAbsoluteAsset(image, siteUrl),
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      // A card the build drew is the page title set large, so the title is
      // what it says.
      imageAlt: imageWidth == null ? null : title,
      siteName: siteName,
      alternates: alternates,
      defaultAlternate: defaultAlternate,
      robots: robots,
    ) + (jsonLd.isEmpty ? '' : '\n$jsonLd'),
  );

  // Outside the marked region deliberately. dvSeoApply rewrites what is
  // between its markers, and the shell's icon link is not in there -- it is a
  // tag Flutter wrote, and replacing it is the only way a page gets its own
  // icon rather than a second one next to the application's.
  html = dvApplyFavicon(html, favicon);

  if (content != null && content.trim().isNotEmpty) {
    html = _injectContent(html, content);
  }
  return html;
}

/// Markers so a rebuild replaces the block rather than adding another.
const String _openBody = '<!-- dartvel:prerendered -->';
const String _closeBody = '<!-- /dartvel:prerendered -->';

/// Put the prerendered text in the body.
///
/// The body is empty until JavaScript runs, so without this a crawler sees
/// nothing. The text comes from the rendered page, which renders whatever is
/// in the database, so it is escaped like any other untrusted value.
String _injectContent(String html, String content) {
  final cleaned = html.replaceAll(
      RegExp('$_openBody.*?$_closeBody\n?', dotAll: true), '');
  final at = dvBodyEndInsertionPoint(cleaned);
  if (at < 0) return cleaned;

  // Off-screen rather than hidden: `display: none` is ignored by some
  // crawlers and treated as cloaking by others, while a positioned element is
  // read normally and never seen.
  final block = '$_openBody\n'
      '<div id="dartvel-prerendered" style="position:absolute;left:-9999px;'
      'top:auto;width:1px;height:1px;overflow:hidden;">'
      '${const HtmlEscape(HtmlEscapeMode.element).convert(content)}'
      '</div>\n$_closeBody\n';
  return '${cleaned.substring(0, at)}$block${cleaned.substring(at)}';
}


/// What one route's page is made from: everything [dvRenderRoutePage] needs,
/// and nothing that varies by request.
///
/// The static build makes one per route and renders it; the web-server build
/// writes the same values into its manifest, and the server reads them back
/// and renders the same page on request.
class DVRoutePage {
  const DVRoutePage({
    required this.route,
    required this.title,
    this.description,
    this.siteUrl,
    this.image,
    this.imageWidth,
    this.imageHeight,
    this.siteName,
    this.alternates = const <String, String>{},
    this.defaultAlternate,
    this.favicon,
    this.schemaType,
    this.robots,
    this.content,
    this.html,
    this.text = const <String>[],
    this.structuredData,
    this.confirmed = '',
  });

  factory DVRoutePage.fromJson(Map<String, Object?> json) => DVRoutePage(
        route: '${json['route'] ?? '/'}',
        title: '${json['title'] ?? ''}',
        description: json['description'] as String?,
        siteUrl: json['siteUrl'] as String?,
        image: json['image'] as String?,
        imageWidth: (json['imageWidth'] as num?)?.toInt(),
        imageHeight: (json['imageHeight'] as num?)?.toInt(),
        siteName: json['siteName'] as String?,
        alternates: <String, String>{
          for (final MapEntry<Object?, Object?> e
              in ((json['alternates'] as Map?) ?? const <Object?, Object?>{}).entries)
            '${e.key}': '${e.value}',
        },
        defaultAlternate: json['defaultAlternate'] as String?,
        favicon: json['favicon'] as String?,
        schemaType: json['schemaType'] as String?,
        robots: json['robots'] as String?,
        content: json['content'] as String?,
        html: json['html'] as String?,
        text: <String>[
          for (final Object? line in (json['text'] as List?) ?? const <Object?>[])
            '$line',
        ],
        structuredData: (json['structuredData'] as Map?)?.cast<String, Object?>(),
      );

  final String route;
  final String title;
  final String? description;
  final String? siteUrl;
  final String? image;

  /// The size of [image] when the build knows it (a card it drew), for
  /// og:image:width and og:image:height.
  final int? imageWidth;
  final int? imageHeight;
  final String? siteName;
  final Map<String, String> alternates;
  final String? defaultAlternate;

  /// The page's own icon, as the build resolved it.
  final String? favicon;

  /// What the page is, for its structured data; null is a WebPage.
  final String? schemaType;

  /// What crawlers may do with the page, as a robots meta says it:
  /// `noindex, nofollow` for a page no search engine should keep, such as
  /// Studio's. Null writes no tag.
  final String? robots;

  /// Prerendered text a model page carries in its metadata.
  final String? content;

  /// The crawler-visible document captured from the page's semantics tree:
  /// headings, links, emphasis and code blocks, as the app declares them.
  final String? html;

  /// Plain lines from the page's source, used only when nothing was captured.
  final List<String> text;

  /// The page's own JSON-LD, from its data (a data model's page, a page Studio
  /// published). It takes the place of the generated WebPage block, in the
  /// same spot, so a page never carries two.
  final Map<String, Object?>? structuredData;

  /// The words the request's own page data says: the runs of [html] drawn
  /// from the project's capture answers that are served (capture_data.dart).
  /// Only known at request time, so never written to the manifest.
  final String confirmed;

  /// The same page at [path], for a route matched by a pattern, and on the
  /// site at [siteUrl] when one is given: a host of `dartvel.hosts` shows a
  /// route at its own path on its own origin.
  DVRoutePage at(String path, {String? siteUrl}) =>
      path == route && (siteUrl == null || siteUrl == this.siteUrl)
      ? this
      : DVRoutePage(
          route: path,
          title: title,
          description: description,
          siteUrl: siteUrl ?? this.siteUrl,
          image: image,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
          siteName: siteName,
          alternates: alternates,
          defaultAlternate: defaultAlternate,
          favicon: favicon,
          schemaType: schemaType,
          robots: robots,
          content: content,
          html: html,
          text: text,
          structuredData: structuredData,
          confirmed: confirmed,
        );

  /// This page saying the request's values where the build captured the
  /// sample's: [sample] is the project's capture answers, [request] the
  /// same endpoints read as the request's own visitor (dvAlignCaptureData).
  /// This page as it is when the two cannot be lined up: what it says from
  /// the sample is then left out as it always was (capture_data.dart).
  DVRoutePage saying(Map<String, Object?> sample, Map<String, Object?> request) {
    final String? captured = html;
    if (captured == null || sample.isEmpty) return this;
    final String? said = dvAlignCaptureData(captured, sample, request);
    if (said == null || said == captured) return this;
    return DVRoutePage(
      route: route,
      title: title,
      description: description,
      siteUrl: siteUrl,
      image: image,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      siteName: siteName,
      alternates: alternates,
      defaultAlternate: defaultAlternate,
      favicon: favicon,
      schemaType: schemaType,
      robots: robots,
      content: content,
      html: said,
      text: text,
      structuredData: structuredData,
      confirmed: confirmed,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'route': route,
        'title': title,
        if (description != null) 'description': description,
        if (siteUrl != null) 'siteUrl': siteUrl,
        if (image != null) 'image': image,
        if (imageWidth != null) 'imageWidth': imageWidth,
        if (imageHeight != null) 'imageHeight': imageHeight,
        if (siteName != null) 'siteName': siteName,
        if (alternates.isNotEmpty) 'alternates': alternates,
        if (defaultAlternate != null) 'defaultAlternate': defaultAlternate,
        if (favicon != null) 'favicon': favicon,
        if (schemaType != null) 'schemaType': schemaType,
        if (robots != null) 'robots': robots,
        if (content != null) 'content': content,
        if (html != null) 'html': html,
        if (text.isNotEmpty) 'text': text,
        if (structuredData != null) 'structuredData': structuredData,
      };
}

/// [page] rendered into [shell]: the head, the structured data, the icon, the
/// crawler-visible document, minified. Called by the static build for every
/// route and by the web server for every request, so the two agree byte for
/// byte.
///
/// The captured document when there is one. The source-literal lines are the
/// last resort for a route nothing captured, and [onUncaptured] is told, so a
/// server that falls back says so.
///
/// [documentPath] is the address the document is read at when that is not
/// the page's own route: the not-found page served for a missing path keeps
/// its own head (canonical, og:url and breadcrumbs name /404, not whatever
/// was asked for), while its body is marked with the path in the address bar
/// so the app takes it over in place there.
String dvRenderRoutePage(
  String shell,
  DVRoutePage page, {
  void Function(String route)? onUncaptured,
  bool minify = true,
  String? documentPath,
}) {
  final String head = dvStaticPage(
    shell: shell,
    route: page.route,
    title: page.title,
    description: page.description,
    siteUrl: page.siteUrl,
    image: page.image,
    imageWidth: page.imageWidth,
    imageHeight: page.imageHeight,
    siteName: page.siteName,
    alternates: page.alternates,
    defaultAlternate: page.defaultAlternate,
    favicon: page.favicon,
    schemaType: page.schemaType,
    robots: page.robots,
    content: page.content,
    structuredData: page.structuredData,
  );
  // What a module switched off since the build contributed is left out
  // (module_marks.dart): the page as the app draws it with the module off.
  // What the capture drew from the project's capture answers is served only
  // where the request's page data says it (capture_data.dart).
  final String? captured = page.html == null ? null : dvKeepConfirmedData(dvWithoutSwitchedOffModules(page.html!), page.confirmed);
  final String body;
  if (captured != null && captured.trim().isNotEmpty) {
    // The page says which modules are off, so the SSR-first layout moves
    // what followed their cards to where the app draws it (no gap, no jump).
    body = dvWithOffModulesMarked(dvApplyPageHtml(head, captured, path: documentPath ?? page.route), dvSwitchedOffModuleIds());
  } else {
    if (page.text.isNotEmpty) onUncaptured?.call(page.route);
    body = dvApplyPageText(head, page.text, path: documentPath ?? page.route);
  }
  // Unminified only for the streaming server, which cuts the head by the
  // shell's own line breaks and minifies nothing it streams.
  return minify ? dvMinifyHtml(body) : body;
}
