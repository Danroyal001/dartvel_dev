/// Which document and which images a route prefetches, worked out from its
/// path and the manifest the build wrote. No DOM here, so every platform
/// can test it and the web implementation can share it.
library dartvel_flutter.routing.route_prefetch_paths;

import 'dart:convert';

import 'package:dartvel_core/dartvel.dart' show DVImageVariants;

import 'client_hosts.dart' show dvPublicLocation;
import 'link_interception.dart' show dvSameOrigin;

/// The manifest `dartvel build web` writes next to index.html.
const String dvPrefetchManifestPath = 'dartvel_prefetch.json';

/// The prerendered page [path] is served as, relative to the base the site is
/// served from -- so a site under `/app/` prefetches `/app/docs`, not
/// `/docs`.
///
/// The address a new tab or a reload asks for, which is the one a prefetch
/// has to match to be of any use: the browser keys what it fetched by URL.
/// On a host with a mount (`dartvel.hosts`) that is the address the host
/// serves the route at: `/docs/x` is `x` on docs.example.com.
String dvPrefetchHref(String path) {
  final String route = _routeKey(dvPublicLocation(path));
  return route == '/' ? './' : route.substring(1);
}

/// Whether [href] (what [dvPrefetchHref] returns) is the document already
/// open at [open], resolved against the page's [base].
///
/// A link to the open page -- "Pricing" on the pricing page -- prefetched
/// that page's HTML again, a second download of the document seconds after
/// it loaded. The query and fragment pick data, not a document, and a
/// trailing slash is the same page.
bool dvIsOpenDocument(String href, {required Uri base, required Uri open}) {
  final Uri target = base.resolve(href);
  if (!dvSameOrigin(target, open)) return false;
  return _routeKey(target.path) == _routeKey(open.path);
}

/// The images the build recorded [path] painting on load, or none.
///
/// An image drawn through a variant is recorded with the slot it was laid
/// out in, and fetched at the variant for [devicePixelRatio] -- this screen's,
/// not the build's -- through the same [DVImageVariants.variantUrl] the
/// widget uses, so the link fetches the file the page will ask for. Where
/// there is no variant for it, the image itself, as the widget would.
///
/// Never throws. A missing, stale or mangled manifest is a site without
/// image prefetch, not a link that fails on the way to a tap.
List<String> dvPrefetchImages(
  String? manifest,
  String path, {
  DVImageVariants? variants,
  double devicePixelRatio = 1,
}) {
  if (manifest == null || manifest.isEmpty) return const <String>[];
  final Object? json;
  try {
    json = jsonDecode(manifest);
  } on FormatException {
    return const <String>[];
  }
  if (json is! Map) return const <String>[];
  final Object? routes = json['routes'];
  if (routes is! Map) return const <String>[];
  final Object? route = routes[_routeKey(path)];
  if (route is! Map) return const <String>[];
  final Object? images = route['images'];
  if (images is! List) return const <String>[];
  return <String>[
    for (final Object? image in images)
      if (image case {'url': final String url} when url.isNotEmpty)
        _forThisScreen(image, url, variants, devicePixelRatio),
  ];
}

/// The address to prefetch for one manifest entry.
String _forThisScreen(
  Map<Object?, Object?> image,
  String recorded,
  DVImageVariants? variants,
  double devicePixelRatio,
) {
  if (variants == null || !variants.isActive) return recorded;
  if (image['variant'] case {'src': final String src, 'width': final num width}
      when src.isNotEmpty) {
    return variants.variantUrl(src, width * devicePixelRatio) ?? src;
  }
  return recorded;
}

/// The route as the build names it: no query, no fragment, no trailing
/// slash. `/docs?tab=2` and `/docs/` are the same page.
String _routeKey(String path) {
  String route = Uri.tryParse(path)?.path ?? path;
  if (route.isEmpty) route = '/';
  if (!route.startsWith('/')) route = '/$route';
  if (route.length > 1 && route.endsWith('/')) {
    route = route.substring(0, route.length - 1);
  }
  return route;
}

/// Whether a link to [href] has a document worth prefetching.
///
/// Not the page that is open, which the browser already has. And only on the
/// web: a browser extension's popup has one document of its own and no page
/// per route, so asking for one is a request for a file that is not there.
bool dvPrefetchesDocument(String href, {required Uri base, required Uri open}) =>
    (open.isScheme('http') || open.isScheme('https')) &&
    !dvIsOpenDocument(href, base: base, open: open);
