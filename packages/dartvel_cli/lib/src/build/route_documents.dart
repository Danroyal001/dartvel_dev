/// Each route's crawler-visible document, from its semantics capture, laid
/// out from its SSR-first layout capture when the build has one.
///
/// The layout is a pure function of a route's two capture files and the
/// fonts, and it is the slow part: a site of 225 routes spent 23 seconds
/// laying its documents out one after another on one core. They are worked
/// out in isolates, a share of the routes each, and handed back in the order
/// asked for, so what the build writes is what the loop wrote.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart' show sha256;
import 'package:path/path.dart' as p;

import 'capture_answers.dart';
import 'guarded_capture.dart' show dvSignedInCaptureAnswers;
import 'semantic_html.dart';
import 'semantics_capture.dart' show dvSemanticsPathFor;
import 'package:dartvel_core/dartvel.dart'
    show DVHosts, DVLayoutFont, DVSsrThemePage, dvMarkCaptureData, dvSsrFirstLayoutWithTheme, dvSsrFirstThemeFromPages;
import 'package:yaml/yaml.dart' show loadYaml;

import 'ssr_first_capture.dart'
    show dvApplySsrFirstLayout, dvLayoutCapturePathFor;

/// [route]'s document, or null when it has no capture or its tree is empty
/// (the caller falls back to the page text).
String? dvRouteSemanticHtml(
  String root,
  String route, {
  required bool ssrFirst,
  required Map<String, List<DVLayoutFont>> fonts,
}) {
  final File file = File(dvSemanticsPathFor(root, route));
  if (!file.existsSync()) return null;
  final String html = dvSemanticHtml(DVSemanticNode.listFromJson(file.readAsStringSync()),
      ownHost: dvOwnHostCheck(root));
  if (html.trim().isEmpty) return null;
  // What the page drew from the project's capture answers is marked, so the
  // server says it only where the request's page data does (gap H12).
  // Signed in: a guarded route is captured with the stand-in session, whose
  // words are sample data too (guarded_capture.dart).
  final DVCaptureAnswers answers = dvSignedInCaptureAnswers(root);
  final List<String> data = answers.values;
  final List<String> ids = answers.ids;
  if (!ssrFirst) return dvMarkCaptureData(html, data, ids: ids);
  return dvMarkCaptureData(dvApplySsrFirstLayout(root, route, html, fonts), data, ids: ids);
}

/// [dvRouteSemanticHtml] for every one of [routes], on up to [workers]
/// isolates (by default the cores, less one for the build itself).
///
/// With a [cache], a route whose inputs are byte for byte those of a kept
/// document ([dvRouteDocumentKey]) gets that document without being laid out
/// again, and each document laid out is kept.
Future<Map<String, String?>> dvRouteSemanticHtmlInParallel(
  String root,
  List<String> routes, {
  required bool ssrFirst,
  required Map<String, List<DVLayoutFont>> fonts,
  int? workers,
  DVDocumentCache? cache,
}) async {
  final Map<String, String?> all = <String, String?>{};
  final Map<String, String> keys = <String, String>{};
  final List<String> toLayOut = <String>[];
  for (final String route in routes) {
    if (cache == null) {
      toLayOut.add(route);
      continue;
    }
    final String key = keys[route] = dvRouteDocumentKey(root, route, ssrFirst: ssrFirst, fonts: fonts, tool: cache.toolIdentity);
    final ({bool hit, String? value}) kept = cache.read(key);
    if (kept.hit) {
      all[route] = kept.value;
    } else {
      toLayOut.add(route);
    }
  }
  if (toLayOut.isNotEmpty) {
    final int count = (workers ?? Platform.numberOfProcessors - 1).clamp(1, toLayOut.length);
    // Every count-th route, so a run of long pages is shared out.
    final List<List<String>> shares = <List<String>>[
      for (int share = 0; share < count; share++)
        <String>[for (int index = share; index < toLayOut.length; index += count) toLayOut[index]],
    ];
    final List<Map<String, String?>> done = await Future.wait(<Future<Map<String, String?>>>[
      for (final List<String> share in shares)
        Isolate.run(() => <String, String?>{
          for (final String route in share) route: dvRouteSemanticHtml(root, route, ssrFirst: ssrFirst, fonts: fonts),
        }),
    ]);
    for (final Map<String, String?> part in done) {
      all.addAll(part);
      if (cache != null) {
        part.forEach((String route, String? html) => cache.write(keys[route]!, html));
      }
    }
  }
  return <String, String?>{for (final String route in routes) route: all[route]};
}

/// The key a route's document is kept under: every input
/// [dvRouteSemanticHtml] reads, by content. The route's semantics tree and
/// layout capture (a missing file is recorded as missing), whether the
/// layout applies, the fonts, the pubspec (its `seo.siteUrl` and
/// `dartvel.hosts` decide which links stay in the tab), and [tool], the code
/// that lays it out.
String dvRouteDocumentKey(
  String root,
  String route, {
  required bool ssrFirst,
  required Map<String, List<DVLayoutFont>> fonts,
  required String tool,
}) {
  final List<int> parts = <int>[];
  void text(String label, String value) => parts
    ..addAll(utf8.encode('$label\u0000$value'))
    ..add(0);
  void file(String label, String path) {
    final File source = File(path);
    text(label, source.existsSync() ? sha256.convert(source.readAsBytesSync()).toString() : 'missing');
  }

  text('kind', 'route-document');
  text('tool', tool);
  text('route', route);
  text('ssrFirst', '$ssrFirst');
  text('fonts', dvLayoutFontsKey(fonts));
  file('pubspec', p.join(root, 'pubspec.yaml'));
  file('tree', dvSemanticsPathFor(root, route));
  file('layout', dvLayoutCapturePathFor(root, route));
  file('answers', p.join(root, dvCaptureAnswersFolder, dvCaptureAnswersFile));
  return sha256.convert(parts).toString();
}

/// [fonts] as one string: every family, file, weight and style, in order.
String dvLayoutFontsKey(Map<String, List<DVLayoutFont>> fonts) => jsonEncode(<Object?>[
      for (final MapEntry<String, List<DVLayoutFont>> family in fonts.entries)
        <Object?>[
          family.key,
          for (final DVLayoutFont font in family.value) <Object?>[font.url, font.weight, font.style],
        ],
    ]);

/// What the build works out from the captures and keeps between builds: each
/// route's document and the data-page theme, one file per key under
/// [directory]. A key ([dvRouteDocumentKey]) is a hash of every input,
/// [toolIdentity] (the code) among them, so a kept value is never stale; a
/// different input is a different key.
class DVDocumentCache {
  DVDocumentCache(this.directory, {required this.toolIdentity});

  /// The cache under [cacheRoot], or null when it is turned off (`--no-cache`)
  /// or the code that would fill it cannot be named: with no name for the
  /// code, a document laid out by other code could be handed back.
  static DVDocumentCache? open(String cacheRoot, {required String? toolIdentity, bool enabled = true}) =>
      !enabled || toolIdentity == null
          ? null
          : DVDocumentCache(Directory(p.join(cacheRoot, 'documents')), toolIdentity: toolIdentity);

  final Directory directory;
  final String toolIdentity;

  /// Values handed back and values worked out, in this build.
  int reused = 0;
  int computed = 0;

  File _file(String key) => File(p.join(directory.path, key));

  /// The value kept under [key]: `hit` false when there is none.
  ({bool hit, String? value}) read(String key) {
    final File file = _file(key);
    try {
      final List<int> bytes = file.readAsBytesSync();
      // One byte saying whether there is a value, then the value.
      if (bytes.isEmpty || (bytes.first != 0x30 && bytes.first != 0x31)) return (hit: false, value: null);
      reused++;
      try {
        // Kept in use: pruning removes what no build has read for a while.
        file.setLastModifiedSync(DateTime.now());
      } on FileSystemException {
        // A cache that cannot be touched still answers.
      }
      return (hit: true, value: bytes.first == 0x30 ? null : utf8.decode(bytes.sublist(1)));
    } on FileSystemException {
      return (hit: false, value: null);
    } on FormatException {
      return (hit: false, value: null);
    }
  }

  /// Keeps [value] (null too) under [key]. Written beside its name and
  /// renamed into place, so a build reading the cache never reads half a
  /// value.
  void write(String key, String? value) {
    computed++;
    try {
      directory.createSync(recursive: true);
      final File partial = File('${_file(key).path}.partial-$pid')
        ..writeAsBytesSync(<int>[if (value == null) 0x30 else ...<int>[0x31, ...utf8.encode(value)]]);
      partial.renameSync(_file(key).path);
    } on FileSystemException {
      // A build is not failed for a cache it could not fill.
    }
  }

  /// Removes what no build has read or written for [unused].
  void prune({Duration unused = const Duration(days: 14)}) {
    if (!directory.existsSync()) return;
    final DateTime before = DateTime.now().subtract(unused);
    try {
      for (final FileSystemEntity entity in directory.listSync()) {
        if (entity is File && entity.lastModifiedSync().isBefore(before)) entity.deleteSync();
      }
    } on FileSystemException {
      // Another build pruning at the same time.
    }
  }
}

/// Whether a host is the application's own: its `seo.siteUrl` or one of
/// `dartvel.hosts` in [root]'s pubspec.yaml. A link to one stays in this tab
/// on the server-rendered page, as the running app keeps it
/// (dvLinkLeavesTheSite in dartvel_flutter). Read once per root.
bool Function(String host) dvOwnHostCheck(String root) => _ownHostChecks.putIfAbsent(root, () {
      Object? dartvel;
      try {
        final File pubspec = File('$root/pubspec.yaml');
        final Object? document = pubspec.existsSync() ? loadYaml(pubspec.readAsStringSync()) : null;
        dartvel = document is Map ? _plainYaml(document['dartvel']) : null;
      } on Object {
        dartvel = null;
      }
      final Map<String, Object?> config = dartvel is Map<String, Object?> ? dartvel : const <String, Object?>{};
      final Object? seo = config['seo'];
      final String? siteUrl = seo is Map && seo['siteUrl'] is String ? seo['siteUrl']! as String : null;
      final String? siteHost = siteUrl == null ? null : Uri.tryParse(siteUrl)?.host.toLowerCase();
      final DVHosts hosts = DVHosts.parse(config['hosts'], defaultSiteUrl: siteUrl).hosts;
      return (String host) =>
          (siteHost != null && siteHost.isNotEmpty && host == siteHost) ||
          (hosts.entries.isNotEmpty && hosts.match(host) != null);
    });

final Map<String, bool Function(String host)> _ownHostChecks = <String, bool Function(String host)>{};

/// Forgets what [dvOwnHostCheck] read, so the next call reads the pubspec
/// again (a test that edits it).
void dvForgetOwnHostChecks() => _ownHostChecks.clear();

Object? _plainYaml(Object? value) {
  if (value is Map) {
    return <String, Object?>{for (final MapEntry<Object?, Object?> entry in value.entries) '${entry.key}': _plainYaml(entry.value)};
  }
  if (value is List) return <Object?>[for (final Object? item in value) _plainYaml(item)];
  return value;
}

/// The key the data-page theme worked out from [routes] is kept under: each
/// route's semantics tree and layout capture (a missing file recorded as
/// missing), in order, the fonts, the pubspec and [tool], the code.
String dvSsrThemeKey(
  String root,
  List<String> routes, {
  required Map<String, List<DVLayoutFont>> fonts,
  required String tool,
}) {
  final List<int> parts = <int>[];
  void text(String label, String value) => parts
    ..addAll(utf8.encode('$label\u0000$value'))
    ..add(0);
  String hashOf(String path) {
    final File source = File(path);
    return source.existsSync() ? sha256.convert(source.readAsBytesSync()).toString() : 'missing';
  }

  text('kind', 'ssr-theme');
  text('tool', tool);
  text('fonts', dvLayoutFontsKey(fonts));
  text('pubspec', hashOf(p.join(root, 'pubspec.yaml')));
  for (final String route in routes) {
    text('route', route);
    text('tree', hashOf(dvSemanticsPathFor(root, route)));
    text('layout', hashOf(dvLayoutCapturePathFor(root, route)));
  }
  return sha256.convert(parts).toString();
}

/// Every route's SSR-first document and the data-page theme (the app's look
/// for a page the build could not capture), from one layout per route.
///
/// Both are laid out from the same capture of the same page, and the build
/// used to lay each page out twice, once for each, at the same time. The
/// documents are [dvRouteSemanticHtmlInParallel]'s (with `ssrFirst`) and the
/// theme is `dvSsrFirstThemeInParallel` of each route's semantic HTML, byte
/// for byte. With a [cache], a theme whose inputs are unchanged
/// ([dvSsrThemeKey]) is reused and so is each unchanged route's document;
/// otherwise every route is laid out (each document comes with its theme
/// part) and both are kept.
Future<({Map<String, String?> documents, String? theme})> dvRouteDocumentsAndTheme(
  String root,
  List<String> routes, {
  required Map<String, List<DVLayoutFont>> fonts,
  int? workers,
  DVDocumentCache? cache,
}) async {
  String? themeKey;
  if (cache != null) {
    themeKey = dvSsrThemeKey(root, routes, fonts: fonts, tool: cache.toolIdentity);
    final ({bool hit, String? value}) kept = cache.read(themeKey);
    if (kept.hit) {
      return (
        documents: await dvRouteSemanticHtmlInParallel(root, routes,
            ssrFirst: true, fonts: fonts, workers: workers, cache: cache),
        theme: kept.value,
      );
    }
  }
  final int count = (workers ?? Platform.numberOfProcessors - 1).clamp(1, routes.isEmpty ? 1 : routes.length);
  // Every count-th route, so a run of long pages is shared out.
  final List<List<(int, String)>> shares = <List<(int, String)>>[
    for (int share = 0; share < count; share++)
      <(int, String)>[for (int index = share; index < routes.length; index += count) (index, routes[index])],
  ];
  final List<List<(int, String?, DVSsrThemePage?)>> done =
      await Future.wait(<Future<List<(int, String?, DVSsrThemePage?)>>>[
    for (final List<(int, String)> share in shares)
      Isolate.run(() {
        // Only the first page with a theme part lends the theme its layout,
        // and the first of all is the first of its share; the others travel
        // back without theirs.
        bool first = true;
        return <(int, String?, DVSsrThemePage?)>[
          for (final (int index, String route) in share)
            switch (_documentAndThemePart(root, route, fonts)) {
              (document: final String? document, theme: final DVSsrThemePage page) when first => (() {
                  first = false;
                  return (index, document, page);
                })(),
              (document: final String? document, theme: final DVSsrThemePage? page) =>
                (index, document, page?.withoutLayout),
            },
        ];
      }),
  ]);
  final List<String?> documents = List<String?>.filled(routes.length, null);
  final List<DVSsrThemePage?> parts = List<DVSsrThemePage?>.filled(routes.length, null);
  for (final List<(int, String?, DVSsrThemePage?)> share in done) {
    for (final (int index, String? document, DVSsrThemePage? part) in share) {
      documents[index] = document;
      parts[index] = part;
    }
  }
  final String? theme = dvSsrFirstThemeFromPages(parts, fonts: fonts);
  if (cache != null) {
    for (int index = 0; index < routes.length; index++) {
      cache.write(dvRouteDocumentKey(root, routes[index], ssrFirst: true, fonts: fonts, tool: cache.toolIdentity),
          documents[index]);
    }
    cache.write(themeKey!, theme);
  }
  return (
    documents: <String, String?>{for (int index = 0; index < routes.length; index++) routes[index]: documents[index]},
    theme: theme,
  );
}

/// [route]'s document, as [dvRouteSemanticHtml] gives it with `ssrFirst`,
/// and its theme part, as the theme reads it: none without a tree, with an
/// empty tree, or without a readable layout capture with widths.
({String? document, DVSsrThemePage? theme}) _documentAndThemePart(
    String root, String route, Map<String, List<DVLayoutFont>> fonts) {
  // What the page drew from the capture answers is marked, as in
  // [dvRouteSemanticHtml]: this is the document the binary serves.
  final ({String? document, DVSsrThemePage? theme}) part = _unmarkedDocumentAndThemePart(root, route, fonts);
  final String? document = part.document;
  if (document == null) return part;
  final DVCaptureAnswers answers = dvSignedInCaptureAnswers(root);
  return (document: dvMarkCaptureData(document, answers.values, ids: answers.ids), theme: part.theme);
}

({String? document, DVSsrThemePage? theme}) _unmarkedDocumentAndThemePart(
    String root, String route, Map<String, List<DVLayoutFont>> fonts) {
  final File tree = File(dvSemanticsPathFor(root, route));
  if (!tree.existsSync()) return (document: null, theme: null);
  final String html = dvSemanticHtml(DVSemanticNode.listFromJson(tree.readAsStringSync()),
      ownHost: dvOwnHostCheck(root));
  if (html.trim().isEmpty) return (document: null, theme: null);
  final File layout = File(dvLayoutCapturePathFor(root, route));
  if (!layout.existsSync()) return (document: html, theme: null);
  final Object? capture;
  try {
    capture = jsonDecode(layout.readAsStringSync());
  } on FormatException {
    return (document: html, theme: null);
  }
  if (capture is! Map) return (document: html, theme: null);
  return dvSsrFirstLayoutWithTheme(html, capture.cast<String, Object?>(), fonts: fonts);
}
