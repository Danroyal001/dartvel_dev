/// `/sitemap.xml` with the pages that exist only at request time.
///
/// The build writes a sitemap of every page it knows about. A blog's posts,
/// written after the deploy, are not among them. Rather than a second
/// sitemap per module that nothing links to, a project's (or a mounted
/// module's) `lib/backend/page_data/index.dart` may export
/// `dartvelSitemapEntries`, a [DVSitemapSource]; the generated server hands
/// them to the server, which answers `/sitemap.xml` with the built file plus
/// their entries, made absolute on the same address the built entries use.
library;

import 'dart:async';

import '../modules/modules.dart' show dvModuleRegistry;

/// One page for the sitemap: a path of this site and, when known, when it
/// last changed.
class const DVSitemapUrl(final String path, {final DateTime? lastModified});

/// Where the entries for pages the build could not list come from.
typedef DVSitemapSource = FutureOr<Iterable<DVSitemapUrl>> Function();

/// [source], a mounted module's own entries, under [mount]; none while
/// module [id] is switched off. [enabled] decides that; by default the
/// running registry does.
DVSitemapSource dvMountedSitemap(
  String id,
  String mount,
  DVSitemapSource source, {
  bool Function(String id)? enabled,
}) {
  final bool Function(String id) isOn =
      enabled ?? (String id) => dvModuleRegistry.maybeGet(id)?.enabled ?? true;
  final String base = mount == '/' ? '' : mount.replaceAll(RegExp(r'/+$'), '');
  return () async {
    if (!isOn(id)) return const <DVSitemapUrl>[];
    return <DVSitemapUrl>[
      for (final DVSitemapUrl url in await source())
        DVSitemapUrl(
          base.isEmpty ? url.path : (url.path == '/' ? base : '$base${url.path}'),
          lastModified: url.lastModified,
        ),
    ];
  };
}

/// [sitemap], a sitemaps.org urlset the build wrote, with the entries of
/// every one of [sources] added on [origin].
///
/// An entry already listed is not repeated. Only site paths are written --
/// `/x`, never `//host/x` or a full URL -- so a source cannot put another
/// site's address in this one's sitemap. A source that fails is left out and
/// the rest still answer: one broken module must not cost the whole site its
/// sitemap.
Future<String> dvSitemapWithLive(
  String sitemap, {
  required String origin,
  required Iterable<DVSitemapSource> sources,
}) async {
  final int close = sitemap.lastIndexOf('</urlset>');
  if (close < 0) return sitemap;
  final String base = origin.replaceAll(RegExp(r'/+$'), '');
  final Set<String> listed = <String>{
    for (final RegExpMatch match in RegExp(r'<loc>([^<]*)</loc>').allMatches(sitemap)) _unescape(match.group(1)!),
  };
  final StringBuffer added = StringBuffer();
  for (final DVSitemapSource source in sources) {
    final Iterable<DVSitemapUrl> urls;
    try {
      urls = await source();
    } on Object {
      continue;
    }
    for (final DVSitemapUrl url in urls) {
      final String path = url.path;
      if (!path.startsWith('/') || path.startsWith('//')) continue;
      final String loc = '$base${Uri(path: path).toString()}';
      if (!listed.add(loc)) continue;
      added.write('<url><loc>${_escape(loc)}</loc>');
      final DateTime? modified = url.lastModified;
      if (modified != null) {
        added.write('<lastmod>${modified.toUtc().toIso8601String().split('.').first}Z</lastmod>');
      }
      added.write('</url>\n');
    }
  }
  if (added.isEmpty) return sitemap;
  return '${sitemap.substring(0, close)}$added${sitemap.substring(close)}';
}

/// [sitemap] without the entries whose page [drop] answers true for: a
/// switched-off module's pages, written into the sitemap when the site was
/// built, while the server answers them with not found. [drop] is given each
/// entry's path, decoded (`/` for the site's root). Every other entry, and
/// the file around them, stays exactly as written.
String dvSitemapWithout(String sitemap, bool Function(String path) drop) =>
    sitemap.replaceAllMapped(RegExp(r'[ \t]*<url>\s*<loc>([^<]*)</loc>[\s\S]*?</url>\n?'), (Match match) {
      final Uri? address = Uri.tryParse(_unescape(match.group(1)!.trim()));
      if (address == null) return match.group(0)!;
      String path = address.path.isEmpty ? '/' : address.path;
      try {
        path = Uri.decodeComponent(path);
      } on ArgumentError {
        // Kept as written: a malformed escape is still compared as text.
      }
      return drop(path) ? '' : match.group(0)!;
    });

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

String _unescape(String text) => text
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');
