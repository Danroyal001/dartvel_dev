// Every page a running web-server binary serves says something to a crawler,
// and Studio refuses a stranger.
//
// dartvel.dev is served by `dartvel build web-server`, which renders each page
// on request rather than from a prerendered file. crawler_text_check.dart
// reads the static bundle; this asks the server, so a binary that answered
// every path with the bare shell -- a title and no text -- fails here even
// when the static build is fine.
//
// For each page in the server's own sitemap.xml: a 200, a <title>, a meta
// description, and at least [min-words] words in the crawler block. Then:
// HEAD / is a 200; a signed-out /__studio/ is sent to /__studio/login, the
// Studio app's sign-in page, while Studio's data and API answer a stranger as an
// unknown path does; the image endpoint resizes one of the site's images; and
// the site search finds a page by a word the docs use.
//
// Usage: dart tool/ci/server_pages_check.dart <base-url> [min-words]
import 'dart:convert';
import 'dart:io';

final HttpClient _client = HttpClient()..autoUncompress = true;

Future<(int, String, ContentType?)> _get(Uri uri) async {
  final HttpClientRequest request = await _client.getUrl(uri);
  request.followRedirects = false;
  final HttpClientResponse response = await request.close();
  final List<int> bytes = await response
      .fold<List<int>>(<int>[], (List<int> all, List<int> part) => all..addAll(part));
  return (response.statusCode, utf8.decode(bytes, allowMalformed: true), response.headers.contentType);
}

String _crawlerText(String html) {
  final RegExpMatch? found = RegExp(
    // To the block's own end, past the layout divs inside it and the
    // handover script after it.
    r'<div class="dv-fallback"[^>]*>([\s\S]*?)</div>\s*'
    r'(?:<script>[\s\S]*?</script>\s*)?<!-- /dartvel:text -->',
  ).firstMatch(html);
  if (found == null) return '';
  return found
      .group(1)!
      // The document's stylesheet is not text anybody reads.
      .replaceAll(RegExp(r'<(style|script)\b[\s\S]*?</\1>'), ' ')
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

int _words(String text) =>
    text.isEmpty ? 0 : text.split(' ').where((String w) => w.isNotEmpty).length;

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.length > 2) {
    stderr.writeln('usage: server_pages_check.dart <base-url> [min-words]');
    exit(2);
  }
  final Uri base = Uri.parse(args.first);
  final int minimum = args.length == 2 ? int.parse(args[1]) : 25;
  final List<String> problems = <String>[];

  final (int sitemapStatus, String sitemap, _) = await _get(base.resolve('/sitemap.xml'));
  if (sitemapStatus != 200) {
    stderr.writeln('::error::sitemap.xml answered $sitemapStatus');
    exit(1);
  }
  final List<String> paths = <String>[
    for (final RegExpMatch m in RegExp(r'<loc>([^<]+)</loc>').allMatches(sitemap))
      Uri.parse(m.group(1)!.trim()).path,
  ];
  if (paths.isEmpty) {
    stderr.writeln('::error::sitemap.xml lists no pages');
    exit(1);
  }

  for (final String path in paths) {
    final String route = path.isEmpty ? '/' : path;
    final (int status, String html, _) = await _get(base.resolve(route));
    if (status != 200) {
      problems.add('$route answered $status');
      continue;
    }
    if (!RegExp(r'<title>[^<]+</title>').hasMatch(html)) {
      problems.add('$route has no <title>');
    }
    if (!RegExp(r'<meta name="description" content="[^"]+"').hasMatch(html)) {
      problems.add('$route has no meta description');
    }
    final int count = _words(_crawlerText(html));
    if (count < minimum) problems.add('$route says $count words to a crawler');
  }

  // HEAD answers as GET does: a monitor or a crawler that asks HEAD first
  // must not be told the home page is not there.
  final HttpClientRequest head = await _client.openUrl('HEAD', base.resolve('/'));
  final HttpClientResponse headResponse = await head.close();
  await headResponse.drain<void>();
  if (headResponse.statusCode != 200) {
    problems.add('HEAD / answered ${headResponse.statusCode}');
  }

  // A person arriving at Studio signed out is sent to Studio's own sign-in,
  // which is served at the mount. Studio's files and its API are not pages:
  // a stranger asking for them gets what a path nobody serves gets, compared
  // after taking out the path each was asked for.
  final (int anonymous, _, _) = await _get(base.resolve('/__studio/'));
  final HttpClientRequest studioRequest =
      await _client.getUrl(base.resolve('/__studio/'));
  studioRequest.followRedirects = false;
  final HttpClientResponse studioResponse = await studioRequest.close();
  await studioResponse.drain<void>();
  final String location = studioResponse.headers.value('location') ?? '';
  if (anonymous != 302 || !location.startsWith('/__studio/login?from=')) {
    problems.add('/__studio/ answered an anonymous request $anonymous '
        '${location.isEmpty ? '' : 'to $location '}rather than sending it to '
        '/__studio/login');
  }
  final (int loginStatus, String loginPage, _) =
      await _get(base.resolve('/__studio/login'));
  // The sign-in is a page of the Studio app, so this is the app's shell.
  if (loginStatus != 200 || !loginPage.contains('<title>Studio')) {
    problems.add('/__studio/login answered $loginStatus without the Studio app');
  }
  for (final String studioPath in <String>['/__studio/api/grants', '/__studio/graph.json']) {
    final String unknownPath =
        studioPath.replaceFirst('/__studio', '/zz-no-such-page');
    final (int s, String studio, _) = await _get(base.resolve(studioPath));
    final (int u, String unknown, _) = await _get(base.resolve(unknownPath));
    String strip(String body, String path) => body
        .replaceAll(path, '')
        .replaceAll(path.substring(1), '')
        .replaceAll('/__studio', '')
        .replaceAll('zz-no-such-page', '')
        .replaceAll(RegExp(r'/"'), '"');
    if (s != u || strip(studio, studioPath) != strip(unknown, unknownPath)) {
      problems.add('$studioPath answered an anonymous request ($s) '
          'differently from a path nobody serves ($u)');
    }
  }

  // The image endpoint: one of the site's own images, at a width it serves.
  final (int image, _, ContentType? type) = await _get(base.resolve(
      '/_dartvel/image?src=${Uri.encodeQueryComponent('assets/assets/studio_shots/page-builder.png')}&w=640&q=75'));
  if (image != 200 || type?.primaryType != 'image') {
    problems.add('/_dartvel/image answered $image ($type)');
  }

  // The search behind the search box, asked as the box asks it. It answered
  // every query with a 500 for two days on the live site while every check
  // above passed: the binary read its pages from a directory that is not on
  // disk when the site is packed into the binary, so the index had nothing.
  final (int searchStatus, String searchBody, _) =
      await _get(base.resolve('/api/search?q=signal'));
  Object? found;
  try {
    found = jsonDecode(searchBody);
  } on FormatException {
    found = null;
  }
  if (searchStatus != 200 || found is! List || found.isEmpty) {
    problems.add('/api/search?q=signal answered $searchStatus with '
        '${found is List ? '${found.length} results' : 'no result list'}');
  }

  _client.close(force: true);
  if (problems.isEmpty) {
    stdout.writeln('${paths.length} pages rendered on the server, each with a '
        'title, a description and at least $minimum words; Studio refuses a '
        'stranger; the image endpoint resizes; search finds pages.');
    return;
  }
  stderr.writeln('::error::${problems.length} problems: ${problems.join('; ')}');
  exit(1);
}
