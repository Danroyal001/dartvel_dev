/// Per-route HTML, a sitemap and robots.txt for a static build.
///
/// `dartvel build web` produced one `index.html` for every route. On a static
/// host that is what a crawler gets: four URLs, one title, one description,
/// one body — which is `flutter build web` with extra steps.
///
/// `dartvel prerender` already captures a title and semantic content per
/// route, but it writes `prerender/<route>/meta.json` for a *server* to inject,
/// and a static host has no server to do it. This writes the pages out.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:dartvel_core/dartvel.dart'
    show dvIsErrorPageRoute, dvRobotsTxt, dvStaticCanonical;

export 'package:dartvel_core/dartvel.dart' show dvStaticCanonical, dvStaticPage, dvStructuredData, dvRenderRoutePage, DVRoutePage;


/// Where a route's HTML file goes, relative to the build output.
///
/// Returns null for a route that is not a page: one with a parameter names a
/// shape rather than a document, and writing it produces a file literally
/// called `:id`.
String? dvStaticRoutePath(String route) {
  if (!route.startsWith('/')) return null;
  // A traversal or an empty segment would write outside the output directory.
  if (route.contains('..') || route.contains('//')) return null;
  if (route.contains(':') || route.contains('*')) return null;

  final trimmed = route.replaceAll(RegExp(r'/+$'), '');
  if (trimmed.isEmpty) return 'index.html';
  return '${trimmed.substring(1)}/index.html';
}

/// The routes a generated router guards, read back out of its source.
///
/// The generator knows: it computed the redirect chain to emit it. Nothing
/// downstream could tell, because the only way to ask was to scrape `path:`
/// literals, and a regular expression cannot see the guard block below the
/// path it matched. So the generator now writes the answer down and this
/// reads it.
///
/// A router without the list is one generated before this existed; that is
/// an empty answer rather than an error, because failing a build over a
/// stale generated file would strand anybody mid-upgrade.
Set<String> dvGuardedRoutes(String routerSource) {
  final RegExpMatch? list = RegExp(
    r'dartvelGuardedRoutes\s*=\s*<String>\[([^\]]*)\]',
    dotAll: true,
  ).firstMatch(routerSource);
  if (list == null) return const <String>{};
  return RegExp(r"'([^']*)'")
      .allMatches(list.group(1)!)
      .map((RegExpMatch m) => m.group(1)!)
      .where((String route) => route.isNotEmpty)
      .toSet();
}

/// Routes opting out of shared HTML caching, from the generated router.
Set<String> dvUncachedRoutes(String routerSource) {
  final RegExpMatch? match = RegExp(
    r'dartvelUncachedRoutes\s*=\s*<String>\[([^\]]*)\]',
    dotAll: true,
  ).firstMatch(routerSource);
  if (match == null) return const <String>{};
  return RegExp(r"'([^']*)'")
      .allMatches(match.group(1)!)
      .map((RegExpMatch m) => m.group(1)!)
      .toSet();
}

/// The sign-in page's path, as the generated router assigns it to
/// `dvSignInRoute`, or null for an application with no sign-in page.
///
/// The server sends a signed-out request for a guarded route there, the way
/// the client's gate does, and has no other way to know where it is.
String? dvSignInRouteFrom(String routerSource) => RegExp(
      r"dvSignInRoute\s*=\s*'([^']+)'",
    ).firstMatch(routerSource)?.group(1);

/// What a page or a project says about how a URL should be crawled.
///
/// [changeFrequency] is the sitemaps.org token rather than the enum, because
/// this side of the build reads it back out of a generated file as text. The
/// enum lives in `dartvel_core`, where a page writes it.
class DVSitemapEntry {
  const DVSitemapEntry({this.priority, this.changeFrequency});

  /// Between 0 and 1, relative to the rest of this site and nothing else. It
  /// does not raise a page in anybody's results; it says which of your own
  /// pages to crawl first when a crawler cannot take them all.
  final double? priority;

  final String? changeFrequency;

  /// This entry over [other], field by field.
  ///
  /// Field by field rather than whole: a page that only says it changes
  /// daily should keep the project's priority rather than losing it to the
  /// null it did not write.
  DVSitemapEntry over(DVSitemapEntry? other) => DVSitemapEntry(
        priority: priority ?? other?.priority,
        changeFrequency: changeFrequency ?? other?.changeFrequency,
      );

  bool get isEmpty => priority == null && changeFrequency == null;
}

/// The seven words sitemaps.org defines for `<changefreq>`.
///
/// A crawler drops the whole `<url>` element when one of its children will
/// not validate, so an eighth word here removes the page rather than the
/// hint it was meant to carry.
const Set<String> dvSitemapChangeFrequencies = <String>{
  'always',
  'hourly',
  'daily',
  'weekly',
  'monthly',
  'yearly',
  'never',
};

/// The per-route sitemap entries a generated router declares.
///
/// The generator knows what each page's annotation said and writes it down,
/// for the same reason it writes down which routes it guards: the build
/// cannot read a Dart annotation, and scraping one out of the router with a
/// regular expression is what published every private route.
Map<String, DVSitemapEntry> dvSitemapEntries(String routerSource) {
  final RegExpMatch? map = RegExp(
    r'dartvelSitemapEntries\s*=\s*<String,\s*DVPageSitemap>\{(.*?)\n\};',
    dotAll: true,
  ).firstMatch(routerSource);
  if (map == null) return const <String, DVSitemapEntry>{};

  final Map<String, DVSitemapEntry> entries = <String, DVSitemapEntry>{};
  // `const` optional, because the emitter writes it and a page may have
  // written it too. This pattern required the constructor immediately after
  // the colon, so it matched nothing at all against a real generated router
  // and every entry came back empty -- the reader and the writer were
  // written against each other rather than against a file.
  final RegExp entry = RegExp(
    r"'([^']*)'\s*:\s*(?:const\s+)?DVPageSitemap\(([^)]*)\)",
    dotAll: true,
  );
  for (final RegExpMatch match in entry.allMatches(map.group(1)!)) {
    final String args = match.group(2)!;
    final RegExpMatch? priority =
        RegExp(r'priority:\s*([0-9.]+)').firstMatch(args);
    final RegExpMatch? frequency = RegExp(
      r'changeFrequency:\s*DVSitemapChangeFrequency\.([A-Za-z]+)',
    ).firstMatch(args);
    entries[match.group(1)!] = DVSitemapEntry(
      priority: priority == null ? null : double.tryParse(priority.group(1)!),
      changeFrequency: frequency?.group(1),
    );
  }
  return entries;
}

/// Whether [route] is covered by one of the project's [patterns].
///
/// `**` matches any number of segments, `*` matches one, and a pattern is
/// anchored at both ends -- so `/admin/**` does not take `/superadmin` with
/// it.
///
/// `/admin/**` also excludes `/admin` itself. Publishing the front door of a
/// section whose every child is hidden discloses the same thing the pattern
/// was written to hide, and a reader who writes `/admin/**` means the admin
/// area rather than the admin area minus its index.
bool dvSitemapExcluded(String route, List<String> patterns) {
  for (final String pattern in patterns) {
    if (_matchesGlob(route, pattern)) return true;
    if (pattern.endsWith('/**') &&
        route == pattern.substring(0, pattern.length - 3)) {
      return true;
    }
  }
  return false;
}

bool _matchesGlob(String route, String pattern) {
  final StringBuffer expr = StringBuffer('^');
  int i = 0;
  while (i < pattern.length) {
    if (pattern.startsWith('**', i)) {
      expr.write('.*');
      i += 2;
      continue;
    }
    if (pattern[i] == '*') {
      // One segment, so a single star cannot cross a slash.
      expr.write('[^/]*');
      i++;
      continue;
    }
    expr.write(RegExp.escape(pattern[i]));
    i++;
  }
  expr.write(r'$');
  return RegExp(expr.toString()).hasMatch(route);
}

/// What `dartvel.seo.sitemap` says.
class DVSitemapConfig {
  const DVSitemapConfig({
    this.enabled = true,
    this.exclude = const <String>[],
    this.defaults,
  });

  /// On unless the project turns it off. A site that never configured SEO is
  /// the one that most needs the file written for it.
  final bool enabled;
  final List<String> exclude;
  final DVSitemapEntry? defaults;
}

/// Read `dartvel.seo.sitemap` out of the `dartvel:` section of a pubspec.
///
/// [dv] is that section, which is what the build already holds.
DVSitemapConfig dvSitemapConfig(Object? dv) {
  final Object? seo = _mapValue(dv, 'seo');
  final Object? sitemap = _mapValue(seo, 'sitemap');
  if (sitemap == null) return const DVSitemapConfig();

  final Object? enabled = _mapValue(sitemap, 'enabled');
  final Object? exclude = _mapValue(sitemap, 'exclude');
  final Object? defaults = _mapValue(sitemap, 'defaults');

  return DVSitemapConfig(
    enabled: enabled is bool ? enabled : true,
    exclude: exclude is Iterable
        ? exclude
            .map((Object? e) => e?.toString() ?? '')
            .where((String e) => e.isNotEmpty)
            .toList(growable: false)
        : const <String>[],
    defaults: defaults == null ? null : _entryFromYaml(defaults),
  );
}

DVSitemapEntry? _entryFromYaml(Object? node) {
  final Object? priority = _mapValue(node, 'priority');
  // Both spellings. The XML element is <changefreq>, and a developer who
  // copied the name out of the file they are configuring should not get
  // silence for it.
  final Object? frequency = _mapValue(node, 'changeFrequency') ??
      _mapValue(node, 'changefreq') ??
      _mapValue(node, 'change_frequency');
  final DVSitemapEntry entry = DVSitemapEntry(
    priority: priority is num
        ? priority.toDouble()
        : double.tryParse(priority?.toString() ?? ''),
    changeFrequency: frequency?.toString(),
  );
  return entry.isEmpty ? null : entry;
}

Object? _mapValue(Object? node, String key) {
  if (node is Map) return node[key];
  return null;
}

/// The `<priority>` text for [value], refusing what sitemaps.org will not
/// accept.
///
/// Refused rather than clamped, and named with the route it came from: a 5
/// that silently became a 1 reads as working, and the page somebody wrote it
/// on is the page they cared most about.
String dvSitemapPriority(double value, String where) {
  if (value.isNaN || value < 0 || value > 1) {
    throw ArgumentError.value(
      value,
      'priority',
      'sitemap priority for $where must be between 0 and 1',
    );
  }
  final String text = value.toStringAsFixed(1);
  // 0.85 is a priority somebody meant; keep it rather than rounding it to
  // the nearest tenth behind their back.
  return double.parse(text) == value ? text : value.toString();
}

/// The `<changefreq>` text for [value], refusing an eighth word.
String dvSitemapChangeFrequency(String value, String where) {
  if (!dvSitemapChangeFrequencies.contains(value)) {
    throw ArgumentError.value(
      value,
      'changeFrequency',
      'sitemap changefreq for $where must be one of '
          '${dvSitemapChangeFrequencies.join(', ')}',
    );
  }
  return value;
}

/// A sitemap listing every route that is a page and is not guarded.
///
/// [guarded] is left out entirely rather than listed with a lower priority.
/// The specification's wording is that private routes are excluded, and a
/// sitemap is read by people who were not invited: the guard still refuses
/// them at the door, but the address of an internal tool is worth having on
/// its own.
///
/// [entries] is what each page's own `@DVPage(sitemap: ...)` said, and
/// [defaults] what the project said for the rest. A route neither of them
/// mentions is written as a bare `<loc>`: a priority nobody asked for says
/// the same thing as no priority at all, in more bytes, and a crawler
/// reading it cannot tell it was invented.
String dvSitemap({
  required List<String> routes,
  required String siteUrl,
  List<String> federated = const <String>[],
  Set<String> guarded = const <String>{},
  Map<String, DVSitemapEntry> entries = const <String, DVSitemapEntry>{},
  DVSitemapEntry? defaults,
  List<String> exclude = const <String>[],
  String Function(String route)? publicUrl,
}) {
  final buffer = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    // Before the root element, or it is ignored and the page renders as the
    // browser's raw XML tree with no sign of why. Crawlers skip XSLT
    // entirely, so this costs them nothing.
    ..writeln('<?xml-stylesheet type="text/xsl" href="/sitemap.xsl"?>')
    ..writeln('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">');

  for (final String route in dvPublicDiscoveryRoutes(
    routes: routes, federated: federated, guarded: guarded, exclude: exclude,
  )) {
    final url = const HtmlEscape(HtmlEscapeMode.element)
        // With dartvel.hosts, the page's public URL on the host that owns it;
        // the server answers each host with the entries on its own origin.
        .convert(publicUrl?.call(route) ?? dvStaticCanonical(siteUrl, route));
    final DVSitemapEntry entry =
        (entries[route] ?? const DVSitemapEntry()).over(defaults);
    buffer
      ..writeln('  <url>')
      ..writeln('    <loc>$url</loc>');
    final double? priority = entry.priority;
    if (priority != null) {
      buffer.writeln(
        '    <priority>${dvSitemapPriority(priority, route)}</priority>',
      );
    }
    final String? frequency = entry.changeFrequency;
    if (frequency != null) {
      buffer.writeln(
        '    <changefreq>'
        '${dvSitemapChangeFrequency(frequency, route)}</changefreq>',
      );
    }
    buffer.writeln('  </url>');
  }

  buffer.writeln('</urlset>');
  return buffer.toString();
}

/// A robots.txt that allows crawling and names the sitemap.
///
/// [sitemap] is false when `dartvel.seo.sitemap.enabled` turned the file
/// off. Naming a sitemap the build did not write points a crawler at a 404,
/// which is worse than saying nothing about it.
String dvRobots({required String siteUrl, bool sitemap = true}) =>
    dvRobotsTxt(siteUrl: siteUrl, sitemap: sitemap);

/// What `dartvel prerender` captured for one route.
class DVPrerenderedMeta {
  const DVPrerenderedMeta({this.title, this.content});
  final String? title;
  final String? content;
}

/// Read a prerender `meta.json`, or null if it cannot be read.
///
/// A prerender that half-ran should not stop a release: the page falls back to
/// its configured title rather than failing the build.
DVPrerenderedMeta? dvPrerenderedMeta(String source) {
  try {
    final decoded = jsonDecode(source);
    if (decoded is! Map) return null;
    return DVPrerenderedMeta(
      title: decoded['title'] as String?,
      content: decoded['content'] as String?,
    );
  } on FormatException {
    return null;
  }
}

/// The title each route's page declares, read from the generated router.
///
/// The page already says what it is called -- `@DVPage(title: ...)` reaches
/// the router as a `DVPageScaffoldSpec`. Deriving a title from the path
/// instead throws that away and produces things like
/// "Docs — Dartvel — Flutter, full stack": a capitalised path segment glued to
/// a site title that already contained the site name.
Map<String, String> dvRouteTitles(String routerSource) {
  // class <Name> ... title: '<title>', where the title may be several
  // adjacent literals and may contain an escaped apostrophe. Both reach a
  // <title> tag, so reading half of one is a half heading in a tab and in a
  // search result, with nothing to report it.
  final byClass = <String, String>{};
  final classPattern = RegExp(
    r'class\s+(\w+)\s+extends(?:(?!class\s)[\s\S])*?DVPageScaffoldSpec\(title:\s*('
    '$_literalRun'
    r')',
  );
  for (final RegExpMatch match in classPattern.allMatches(routerSource)) {
    byClass[match.group(1)!] = _joinLiterals(match.group(2)!);
  }

  final titles = <String, String>{};
  for (final MapEntry<String, String> route
      in _routePageClasses(routerSource).entries) {
    final title = byClass[route.value];
    if (title != null && title.isNotEmpty) titles[route.key] = title;
  }
  return titles;
}

/// The sentence each route's page declares, read from the generated router.
///
/// Every page on a site used to ship `dartvel.seo.description`, because
/// `@DVPage` could say what a page was called and not what it was about.
/// Fifty pages with one snippet are fifty pages a search engine has no reason
/// to tell apart. `@DVPage(description:)` becomes a `buildWebSeo` override on
/// the page class, which is what this reads: the same declaration the running
/// page applies, rather than a second copy written for the build.
///
/// A route with no entry keeps the project's own description. Absent is not
/// empty -- writing an empty description over a project that has a good one
/// is worse than repeating it.
Map<String, String> dvRouteDescriptions(String routerSource) {
  // class <Name> ... SeoProps(description: '<sentence>'), where the sentence
  // may be several adjacent literals, because one long enough to be worth
  // writing is wrapped over two or three lines in the page that declares it.
  final Map<String, String> byClass = <String, String>{};
  final RegExp classPattern = RegExp(
    r'class\s+(\w+)\s+extends(?:(?!class\s)[\s\S])*?SeoProps\(description:\s*('
    '$_literalRun'
    r')',
  );
  for (final RegExpMatch match in classPattern.allMatches(routerSource)) {
    byClass[match.group(1)!] = _joinLiterals(match.group(2)!);
  }

  final Map<String, String> descriptions = <String, String>{};
  for (final MapEntry<String, String> route
      in _routePageClasses(routerSource).entries) {
    final String? description = byClass[route.value];
    if (description != null && description.isNotEmpty) {
      descriptions[route.key] = description;
    }
  }
  return descriptions;
}

/// Each route's page class: `path: '<route>'` and the first `const <Name>()`
/// after it, in the route's own definition.
///
/// The first definition of a path wins, and a match never reads past the
/// next `path:`. The router lists every route a second time, in
/// dartvelRouteManifest, and a few hundred characters after its last entries
/// is the first `const <Page>()` of the next table: reading on into it gave
/// /vs/pocketbase the cloud page's title and description on dartvel.dev.
Map<String, String> _routePageClasses(String routerSource) {
  final Map<String, String> classes = <String, String>{};
  final RegExp routePattern = RegExp(
    r"path:\s*'([^']+)'((?:(?!path:)[\s\S]){0,600}?)const\s+(\w+)\(\)",
  );
  for (final RegExpMatch match in routePattern.allMatches(routerSource)) {
    classes.putIfAbsent(match.group(1)!, () => match.group(3)!);
  }
  return classes;
}

/// A single-quoted Dart literal's escapes, as the text they stand for.
///
/// The router carries the literal as the page wrote it, so an apostrophe
/// arrives here as `\'` and would otherwise reach a meta tag that way.
String _unescapeDart(String literal) => literal.replaceAllMapped(
      RegExp(r'\\(.)'),
      (Match m) => switch (m.group(1)!) {
        'n' => '\n',
        't' => '\t',
        'r' => '\r',
        final String other => other,
      },
    );

/// The stylesheet that makes `sitemap.xml` readable.
///
/// A bare urlset renders as the browser's XML tree view: a wall of angle
/// brackets that says nothing about the site. Yoast and AIOSEO have shipped a
/// styled one for years and it costs one processing instruction — crawlers
/// ignore XSLT entirely, because it is applied by browsers.
///
/// The colours come from the application's own theme, so a Dartvel site's
/// sitemap looks like that site rather than like Dartvel. A project that wants
/// something else replaces `web/sitemap.xsl`; this is only written when that
/// file is absent.
String dvSitemapStylesheet({
  required String siteName,
  required String tagline,
  required String accent,
  required String ink,
}) {
  const HtmlEscape text = HtmlEscape(HtmlEscapeMode.element);
  final String name = text.convert(siteName);
  final String sub = text.convert(tagline);

  return '''<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="1.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:sitemap="http://www.sitemaps.org/schemas/sitemap/0.9">
  <xsl:output method="html" encoding="UTF-8" indent="yes"/>

  <xsl:template match="/">
    <html lang="en">
      <head>
        <meta charset="UTF-8"/>
        <meta name="viewport" content="width=device-width, initial-scale=1"/>
        <title>$name — XML sitemap</title>
        <style>
          :root {
            color-scheme: light dark;
            --accent: $accent;
            --ink: $ink;
            --surface: #FFFFFF;
            --raised: #F7F8FB;
            --rule: #E4E7EE;
            --muted: #5A6478;
          }
          /* A sitemap opens in whatever the reader has. One hard-coded
             background is unreadable in the other. */
          @media (prefers-color-scheme: dark) {
            :root {
              --ink: #F3F5F9;
              --surface: #0B1020;
              --raised: #121A2E;
              --rule: #223052;
              --muted: #98A3BA;
            }
          }
          * { box-sizing: border-box; }
          body {
            margin: 0;
            background: var(--surface);
            color: var(--ink);
            font-family: ui-sans-serif, system-ui, -apple-system,
              "Segoe UI", Roboto, sans-serif;
            line-height: 1.55;
          }
          header {
            padding: 56px 24px 40px;
            border-bottom: 1px solid var(--rule);
            background:
              radial-gradient(circle at 88% -10%,
                color-mix(in srgb, var(--accent) 22%, transparent), transparent 45%),
              var(--raised);
          }
          .wrap { width: min(1040px, calc(100% - 44px)); margin: 0 auto; }
          .eyebrow {
            margin: 0 0 10px; color: var(--accent); font-size: 12px;
            font-weight: 700; letter-spacing: .16em; text-transform: uppercase;
          }
          h1 { margin: 0; font-size: clamp(28px, 4vw, 42px); line-height: 1.1; }
          header p { margin: 14px 0 0; color: var(--muted); max-width: 62ch; }
          main { padding: 32px 0 72px; }
          .count {
            display: flex; align-items: baseline; gap: 10px;
            margin: 0 0 18px; color: var(--muted); font-size: 14px;
          }
          .count strong { color: var(--ink); font-size: 22px; }
          table { width: 100%; border-collapse: collapse; font-size: 15px; }
          th {
            text-align: left; padding: 12px 14px; color: var(--muted);
            font-size: 11px; font-weight: 700; letter-spacing: .12em;
            text-transform: uppercase; border-bottom: 1px solid var(--rule);
          }
          td { padding: 13px 14px; border-bottom: 1px solid var(--rule); }
          tr:hover td { background: var(--raised); }
          a { color: var(--accent); text-decoration: none; font-weight: 600; }
          a:hover { text-decoration: underline; }
          .note {
            margin: 26px 0 0; color: var(--muted); font-size: 13px;
            max-width: 70ch;
          }
        </style>
      </head>
      <body>
        <header>
          <div class="wrap">
            <p class="eyebrow">XML sitemap</p>
            <h1>$name</h1>
            <p>$sub</p>
          </div>
        </header>
        <main class="wrap">
          <p class="count">
            <strong><xsl:value-of select="count(sitemap:urlset/sitemap:url)"/></strong>
            <span>pages in this sitemap</span>
          </p>
          <table>
            <tr>
              <th>URL</th>
              <th>Last modified</th>
            </tr>
            <xsl:for-each select="sitemap:urlset/sitemap:url">
              <tr>
                <td><a href="{sitemap:loc}"><xsl:value-of select="sitemap:loc"/></a></td>
                <td><xsl:value-of select="sitemap:lastmod"/></td>
              </tr>
            </xsl:for-each>
          </table>
          <p class="note">
            This page is a stylesheet applied by your browser. A crawler reads
            the XML underneath and never sees any of it.
          </p>
        </main>
      </body>
    </html>
  </xsl:template>
</xsl:stylesheet>
''';
}
/// The head region every route page [dvStaticPage] writes carries.
const String _routePageMarker = '<!-- dartvel:seo -->';

/// Removes route pages an earlier build wrote for routes [routes] no longer
/// has, and returns their paths relative to [webRoot].
///
/// build/web is not emptied between builds, so a page for a removed route
/// stayed there and was deployed with everything else. Only a nested
/// `index.html` carrying a route page's head is removed, and never one with a
/// counterpart in the project's [sourceWeb], which Flutter copies into the
/// output and which is the project's own file. A folder left empty goes with
/// it; one holding anything else keeps it.
List<String> dvRemoveStaleRoutePages({
  required Directory webRoot,
  required Directory sourceWeb,
  required Iterable<String> routes,
}) {
  if (!webRoot.existsSync()) return const <String>[];
  final Set<String> current = <String>{
    for (final String route in routes) ?dvStaticRoutePath(route),
  };
  final List<String> removed = <String>[];
  final List<File> candidates = <File>[
    for (final FileSystemEntity entity
        in webRoot.listSync(recursive: true, followLinks: false))
      if (entity is File && p.basename(entity.path) == 'index.html')
        entity,
  ];
  for (final File file in candidates) {
    final List<String> parts =
        p.split(p.relative(file.path, from: webRoot.path));
    final String relative = p.posix.joinAll(parts);
    if (parts.length < 2 || current.contains(relative)) continue;
    if (File(p.joinAll(<String>[sourceWeb.path, ...parts])).existsSync()) {
      continue;
    }
    final String html;
    try {
      html = file.readAsStringSync();
    } on FileSystemException {
      continue;
    }
    if (!html.contains(_routePageMarker)) continue;
    file.deleteSync();
    removed.add(relative);

    Directory parent = file.parent;
    while (!p.equals(parent.path, webRoot.path) &&
        parent.listSync().isEmpty) {
      parent.deleteSync();
      parent = parent.parent;
    }
  }
  return removed;
}

/// The not-found document a static host serves, or null when this build
/// rendered no not-found page.
///
/// GitHub Pages, Netlify and S3 website hosting each look for a file of this
/// name at the root and cannot be told otherwise, and a site carrying only
/// `404/index.html` falls back to the host's own branding on the one page
/// where branding is the least useful thing it could show.
///
/// A copy of the page the build rendered rather than a document of its own:
/// the not-found page is a route of the application, drawn by
/// `DVNotFoundPage`, with the site's own theme, a heading and a link home --
/// and a second copy of it written here is a second thing to keep in step
/// with the first. Overwritten every build, because build/web is output and
/// "only when absent" would serve the previous deploy's page for ever.
///
/// Null when there is no `404/index.html`: a build whose router was not
/// generated has no page to point at, and a document standing in for one is a
/// page that lies about the site.
File? dvHostNotFoundDocument(Directory web) {
  final File rendered = File(p.join(web.path, '404', 'index.html'));
  if (!rendered.existsSync()) return null;
  return rendered.copySync(p.join(web.path, '404.html'));
}

/// One Dart string literal, with its quotes and any `r` prefix.
///
/// `\'` is matched as one unit, so a literal is not ended on a quote that
/// was escaped.
const String _oneLiteral = r"""(?:r?'(?:[^'\\]|\\.)*'|r?"(?:[^"\\]|\\.)*")""";

/// A run of adjacent string literals, which Dart joins into one string.
const String _literalRun = '$_oneLiteral(?:\\s*$_oneLiteral)*';

/// A run of adjacent Dart string literals, as the one string they stand for.
///
/// A description worth writing is wrapped over two or three lines in the page
/// that declares it, and reaches the router the same way. Reading only the
/// first literal gives back a sentence cut off at its first line, which is
/// worse than reading none: half a description still looks like a whole one
/// in a meta tag, so nothing downstream reports anything wrong.
String _joinLiterals(String run) {
  final StringBuffer joined = StringBuffer();
  for (final RegExpMatch fragment in RegExp(_oneLiteral).allMatches(run)) {
    String value = fragment[0]!;
    final bool raw = value.startsWith('r');
    if (raw) value = value.substring(1);
    if (value.length < 2) continue;
    final String body = value.substring(1, value.length - 1);
    joined.write(raw ? body : _unescapeDart(body));
  }
  return joined.toString();
}

/// The root page's title and description, preferring what the page declares
/// over the project-wide defaults.
///
/// Every other route is handed these by [dvStaticPage], which is given what
/// `@DVPage` declared. The root is written before that loop runs, and was
/// given neither, so the home page kept shipping `dartvel.seo.description`
/// after every other page on the site had stopped. It is the page most likely
/// to be the search result, describing itself the way the whole site used to.
///
/// A home page that declares nothing keeps the project's own sentence: absent
/// is not empty here either.
({String title, String? description}) dvRootHead({
  required String routerSource,
  required String fallbackTitle,
  String? fallbackDescription,
}) =>
    (
      title: dvRouteTitles(routerSource)['/'] ?? fallbackTitle,
      description:
          dvRouteDescriptions(routerSource)['/'] ?? fallbackDescription,
    );

/// One privacy filter for the XML sitemap and public discovery documents.
List<String> dvPublicDiscoveryRoutes({
  required List<String> routes,
  List<String> federated = const [],
  Set<String> guarded = const {},
  List<String> exclude = const [],
}) => <String>{...routes, ...federated}
    .where(
      (route) =>
          !guarded.any((pattern) {
            final expression = pattern
                .split('/')
                .map(
                  (segment) => segment.startsWith(':')
                      ? '[^/]+'
                      : RegExp.escape(segment),
                )
                .join('/');
            return RegExp('^$expression\$').hasMatch(route);
          }) &&
          !dvIsErrorPageRoute(route) &&
          !dvSitemapExcluded(route, exclude) &&
          dvStaticRoutePath(route) != null,
    )
    .toList();

/// A readable fallback for pages without a declared title.
String dvDiscoveryTitle(String route) {
  final parts = route.split('/').where((part) => part.isNotEmpty);
  if (parts.isEmpty) return 'Home';
  final words = parts.last.replaceAll(RegExp('[-_]'), ' ');
  return words.isEmpty
      ? route
      : '${words[0].toUpperCase()}${words.substring(1)}';
}

/// Public page links in the llmstxt.org discovery format.
String dvLlmsTxt({
  required String title,
  required String? description,
  required String siteUrl,
  required List<String> routes,
  List<String> federated = const [],
  Set<String> guarded = const {},
  List<String> exclude = const [],
  Map<String, String> titles = const {},
  Map<String, String> descriptions = const {},
  String Function(String route)? publicUrl,
}) {
  String line(String value) => value.replaceAll(RegExp(r'\s+'), ' ').trim();
  String label(String value) =>
      line(value).replaceAll('[', r'\[').replaceAll(']', r'\]');
  final out = StringBuffer()
    ..writeln('# ${line(title)}')
    ..writeln();
  if (description != null && description.trim().isNotEmpty) {
    out
      ..writeln('> ${line(description)}')
      ..writeln();
  }
  final groups = <String, List<String>>{};
  for (final route in dvPublicDiscoveryRoutes(
    routes: routes,
    federated: federated,
    guarded: guarded,
    exclude: exclude,
  )) {
    final group = route == '/' ? 'Pages' : route.split('/')[1];
    groups.putIfAbsent(group, () => []).add(route);
  }
  for (final group in groups.entries) {
    out
      ..writeln('## ${line(group.key)}')
      ..writeln();
    for (final route in group.value) {
      final url =
          (publicUrl?.call(route) ??
                  (siteUrl.isEmpty ? route : dvStaticCanonical(siteUrl, route)))
              .replaceAll('(', '%28')
              .replaceAll(')', '%29');
      final desc = descriptions[route];
      out.writeln(
        '- [${label(titles[route] ?? (route == '/' ? title : dvDiscoveryTitle(route)))}]($url)'
        '${desc == null || desc.isEmpty ? '' : ': ${line(desc)}'}',
      );
    }
    out.writeln();
  }
  return out.toString();
}
