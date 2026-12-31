import 'dart:io';
import 'dart:convert';
import 'package:dartvel_core/dartvel.dart'
    show dvGuardedShellDocument, dvSignedInNavigation, dvSitemapWithout, DVSiteAddress, DVSitemapSource, dvSitemapWithLive, DVTenants, DVPageRedirect, DVOffSwitches, dvWithPrivacyOptOut, dvGlobalPrivacyControl, dvOffVariable, dvBodyEndInsertionPoint, DVHostRedirect, DVHostRedirectAnswer, dvHostRedirectAnswer, dvRedirectLocation, DVCacheAdapter, DVRoutePage, dvMinifyHtml, dvRenderRoutePage, DVPageData, DVPageDataCache, DVPageDataResolver, DVPageRequest, DVPageStreaming, DVPageVisibility, DVRoutePreloads, DVSiteSeo, DVWebServerSettings, dvFederatedTarget, dvMatchRoute, dvPageChunks, dvRenderPage, dvRenderRoute, dvRoutePreloadsFile, dvShellFirstChunks, dvWithPreloads, dvWithRequestTenant, dvHostedSignInLocation, dvGuardProbePath, dvGuardSignedOutLocation, dvStudioSessionUserId, DVConfiguredRedirect, dvConfiguredRedirect, DVStoredRedirects, DVClientAddress, DVHostedRequest, DVHostSiteFile, DVHosts, dvEffectiveHost, dvHostedRequest, dvHostSiteFileFor, DVSpan, dvCurrentSpan, dvRecordHttpRoute, dvModuleRegistry, DVImageVariants, DVStudioMediaLibrary;
import 'package:dartvel_core/dv.dart' show DV;
import 'package:dartvel_core/dartvel.dart' show DVInterfaceText, dvWithDocumentForms, dvWithRequestSession;
import 'package:dartvel_core/http.dart';
import 'package:dartvel_core/framework.dart' show dvAssetPath;
import 'package:dartvel_core/framework.dart' show DVRenderedPageCache, DVRenderedPage, dvRenderedPagesGeneration, dvMayCacheRenderedPage, dvRenderedPageKey, dvRenderedPageHeaders, dvRenderedPageNotModified, dvPageResolverIsStatic;

import 'package:meta/meta.dart' show visibleForTesting;

import 'capture_answers_serving.dart';
import 'image_endpoint.dart' show dvImageVariantCacheDir, dvImageVariantResponse, dvImageVariantsFor;
import 'site_files.dart';

/// Serve the single-page app's index, with any prerendered metadata for this
/// route injected into it.
///
/// Two things here are deliberate rather than incidental.
///
/// The prerendered values are escaped. `meta.json` is written by prerendering
/// model pages, so a title is whatever is in the database -- a title of
/// `</title><script>...` interpolated raw closes the element and runs.
///
/// The page is encoded as UTF-8 rather than written out as `codeUnits`, which
/// is UTF-16: `é` came out as the single byte 233, which is not a valid UTF-8
/// lead byte, and anything above U+00FF came out as a value that is not a byte
/// at all. ASCII pages looked correct throughout, which is how it survived.
/// The tenant is resolved here and nowhere else on this path. Rendering
/// calls the application's page data resolver, which queries models --
/// tenant-scoped ones included -- and that ran under whatever tenant the
/// process happened to be set to. A customer on their own subdomain was
/// served the default tenant's rows in the title, the description, the
/// structured data and the crawler text, and a crawler indexed them there.
///
/// This is the one request-to-page pipeline: the deployed web-server binary
/// falls back to it for every path its router does not answer, and
/// `dartvel dev --release` (dvWebServerHandler in dartvel_cli) calls it for
/// every path that is not a file or Studio's. Two copies of it drifted:
/// each feature added to one was missing from the other.
///
/// The request's Global Privacy Control signal (`Sec-GPC`) is in force for
/// the page's data as the tenant is: a page is where the measurement an
/// opt-out is about usually starts, and the deployed server's pages ran
/// outside the scope its routes have.
///
/// [serverSettings] and [siteSeo] stand in for what the build declared
/// (`dartvel.server`, `dartvel.seo`), field by field, for a server started
/// with its own (`dartvel dev --release` given a mode or a site name); left
/// null, the build's declaration decides.
Future<Response> dvServePage(
  Request req,
  String spaRoot, {
  DVPageDataResolver? pageData,
  DVPageDataCache? cache,
  DVCacheAdapter? pageStore,
  Future<Set<String>> Function()? publishedRoutes,
  DVWebServerSettings? serverSettings,
  DVSiteSeo? siteSeo,
}) =>
    dvWithRequestTenant(
      req,
      () => dvWithPrivacyOptOut(
        dvGlobalPrivacyControl(req.headers.singleValueMap),
        () => _cachedSsrFallback(
          req,
          spaRoot,
          pageData: pageData,
          cache: cache,
          pageStore: pageStore,
          publishedRoutes: publishedRoutes,
          overrides: (settings: serverSettings, site: siteSeo),
        ),
      ),
    );

/// What a server was started with in place of the build's declaration.
typedef _Overrides = ({DVWebServerSettings? settings, DVSiteSeo? site});

/// The page pipeline under its first name; [dvServePage] is the same function.
Future<Response> handleSsrFallback(
  Request req,
  String spaRoot, {
  DVPageDataResolver? pageData,
  DVPageDataCache? cache,
  DVCacheAdapter? pageStore,
  Future<Set<String>> Function()? publishedRoutes,
}) =>
    dvServePage(req, spaRoot, pageData: pageData, cache: cache, pageStore: pageStore, publishedRoutes: publishedRoutes);

/// What a web-server site answers ahead of its own files, or null when
/// [req] is none of it: a resized image (`/_dartvel/image`), robots.txt and
/// the sitemap for the host or tenant asked, and an HTML file asked for by
/// name with the off switches applied. The deployed server and
/// `dartvel dev --release` both ask this first, so neither has a copy.
Future<Response?> dvSiteFrontResponse(Request req, String spaRoot, {Iterable<DVSitemapSource> sitemapEntries = const <DVSitemapSource>[]}) async {
  // A resized image, before anything else: its address is not a file under
  // spaRoot, and falling through would answer it with the SPA.
  final Response? variant = await dvImageVariantResponse(
    req,
    webRoot: spaRoot,
    variants: dvImageVariantsFor(spaRoot),
    cacheDir: dvImageVariantCacheDir(spaRoot),
    // A Studio Media upload is read from the library, never from the site.
    readMedia: DVStudioMediaLibrary.publicReader,
  );
  if (variant != null) return variant;

  // With dartvel.hosts, robots.txt and the sitemap are per host: each names
  // and lists its own host's pages. The live entries (sitemapEntries) are
  // added to the sitemap first. Null without hosts or live entries, and the
  // built files are served as they always were.
  if (req.method == 'GET' || req.method == 'HEAD') {
    final Response? hostFile = await dvHostSiteFile(req, spaRoot, sitemapEntries: sitemapEntries);
    if (hostFile != null) {
      return req.method == 'GET'
          ? hostFile
          : Response(hostFile.status, headers: hostFile.headers, body: const Stream<List<int>>.empty());
    }
  }

  // An HTML file asked for by name, with the off switches applied as every
  // rendered page has them. Null with nothing off.
  return dvOffSwitchedSiteHtml(req, spaRoot);
}

Future<Response> _handleSsrFallback(
  Request req,
  String spaRoot, {
  DVPageDataResolver? pageData,
  DVPageDataCache? cache,
  DVCacheAdapter? pageStore,
  Future<Set<String>> Function()? publishedRoutes,
  required _Overrides overrides,
}) async {
  // Read through the source registered for the root: the pack inside a
  // web-server binary, the directory everywhere else.
  final String? shell = _servedShell(spaRoot);
  // What a document's <img> lists in its srcset: this build's variants, the
  // same addresses the app asks for (cached per site after the first read).
  DVImageVariants.served = dvImageVariantsFor(spaRoot);
  if (shell == null) {
    return Response.text('SPA index.html not found', status: 404);
  }

  var html = shell;

  // A web-server build wrote a manifest beside the shell: the page is
  // assembled from it on request, with the route's data from the resolver
  // the backend was started with, by the declared mode.
  if (dvSiteHash(spaRoot, 'dartvel_routes.json') != null) {
    // In the request's session scope: a page whose data holds a form reads
    // what a refused post left there (DVDocumentBlock.form). A page that does
    // not never touches it, so it sets no cookie.
    Future<Response> render() => dvWithRequestSession<Response>(req, () => _fromManifest(req, html, spaRoot: spaRoot, pageData: pageData, cache: cache, pageStore: pageStore, publishedRoutes: publishedRoutes, overrides: overrides));
    // The page render as a span of its own inside the request's, so the
    // time spent resolving the route's data and assembling its HTML is
    // separate from the time the router and the middleware took. Named
    // after the route template once it has matched.
    if (dvCurrentSpan == null) return render();
    return DV.ObservabilityAndLogging.tracer.trace('render page', (DVSpan _) => render(),
        attributes: <String, Object>{'dartvel.render.mode': 'server'});
  }

  // Check for prerendered metadata
  final route = req.url.path;
  final cleanRoute =
      route == '/' || route.isEmpty ? 'index' : route.substring(1);
  final String? metaPath = dvAssetPath('prerender/$cleanRoute/meta.json');
  final String? metaJson = metaPath == null ? null : dvSiteText(spaRoot, metaPath);

  if (metaJson != null) {
    try {
      final meta = jsonDecode(metaJson) as Map<String, dynamic>;

      final title = meta['title'] as String?;
      final content = meta['content'] as String?;

      if (title != null) {
        html = html.replaceFirst(RegExp(r'<title>.*?</title>'),
            '<title>${_escape(title)}</title>');
      }

      if (content != null) {
        // Inject semantic prerendered content before the Flutter bootstrap.
        final injection =
            '<div id="semantic-content" style="position:absolute;left:-9999px;'
            'top:auto;width:1px;height:1px;overflow:hidden;">'
            '${_escape(content)}</div>';
        final int bodyEnd = dvBodyEndInsertionPoint(html);
        if (bodyEnd >= 0) html = '${html.substring(0, bodyEnd)}$injection${html.substring(bodyEnd)}';
      }

      // Inject defer to main.dart.js if not present (optional, usually build handles it)
      // html = html.replaceFirst('src="main.dart.js"', 'src="main.dart.js" defer');
    } catch (_) {
      // Keep serving the original HTML if optional SSR content injection fails.
    }
  }

  final headers = Headers()
    ..set('content-type', 'text/html; charset=utf-8');
  return Response(200,
      headers: headers, body: Stream<List<int>>.value(utf8.encode(html)));
}

/// The kept pages, one cache per site, built from what that site's manifest
/// declares: a cache built before the manifest is read would keep every
/// page for the default sixty seconds however long the declaration says.
final Map<String, DVPageDataCache> _caches = <String, DVPageDataCache>{};

DVPageDataCache _cacheFor(String spaRoot, DVWebServerSettings settings, DVCacheAdapter? store) =>
    _caches.putIfAbsent(
      spaRoot,
      () => DVPageDataCache(ttl: settings.cacheTtl, staleFor: settings.staleFor, shared: store),
    );

/// Each site's route preloads, with the content hash they were read at.
///
/// Kept rather than read per request, and re-read when the file changes: a
/// deploy writes a new build over the old one, and a server that kept the
/// first list forever would preload the previous build's parts -- files that
/// no longer exist, fetched on every page.
final Map<String, (String, DVRoutePreloads)> _preloads =
    <String, (String, DVRoutePreloads)>{};

DVRoutePreloads _preloadsFor(String spaRoot) {
  final String? hash = dvSiteHash(spaRoot, dvRoutePreloadsFile);
  if (hash == null) {
    _preloads.remove(spaRoot);
    return DVRoutePreloads.none;
  }
  final (String, DVRoutePreloads)? kept = _preloads[spaRoot];
  if (kept != null && kept.$1 == hash) return kept.$2;
  final DVRoutePreloads read = DVRoutePreloads.parse(dvSiteText(spaRoot, dvRoutePreloadsFile)!);
  _preloads[spaRoot] = (hash, read);
  return read;
}

Future<Response> _fromManifest(
  Request req,
  String shell, {
  required String spaRoot,
  required DVPageDataResolver? pageData,
  required DVPageDataCache? cache,
  required DVCacheAdapter? pageStore,
  required Future<Set<String>> Function()? publishedRoutes,
  required _Overrides overrides,
}) async {
  Map<String, Object?> manifest;
  try {
    final Object? decoded = dvSiteJson(spaRoot, 'dartvel_routes.json');
    manifest = decoded is Map ? decoded.cast<String, Object?>() : <String, Object?>{};
  } on FormatException {
    manifest = <String, Object?>{};
  }
  final Map<String, Object?> routeMap =
      (manifest['routes'] as Map?)?.cast<String, Object?>() ?? <String, Object?>{};
  final String? siteUrl = manifest['siteUrl'] as String?;
  // What dartvel.seo declared. Rendering a route replaces the head block the
  // build wrote into the shell, so without these every served page came out
  // with no description, no image and no site name -- less than the shell it
  // was rendered from, and no worse-looking in a browser.
  final DVSiteSeo site = DVSiteSeo.parse(manifest['site']);
  final DVWebServerSettings settings = overrides.settings ?? DVWebServerSettings.parse(manifest['server']);
  final String raw = _rawPath(req);
  // dartvel.redirects with the ones saved in Studio laid over them (a stored
  // one wins), from a kept copy: no database read per request.
  final Object? redirects = await DVStoredRedirects.current.over(manifest['redirects']);

  // dartvel.hosts redirecting hosts: a domain kept for its links that now
  // lives elsewhere. First of all, since nothing on that host is served.
  // A host that keeps the path answers a path the site redirects in the
  // same hop.
  final DVHostRedirectAnswer? hostMoved = dvHostRedirectAnswer(
    DVHostRedirect.listFromJson(manifest['hostRedirects']),
    host: _requestHost(req),
    rawPath: raw,
    query: req.url.query,
    siteRedirects: redirects,
  );
  if (hostMoved != null) {
    return Response(hostMoved.status, headers: Headers()..set('location', hostMoved.location), body: const Stream<List<int>>.empty());
  }

  // dartvel.redirects: answered before routing, the guard or any rendering, so
  // a declared address never reaches the application's not-found page. On
  // the path as requested, before any host maps it.
  // An address saved as gone is answered 410 with the not-found page, below.
  final DVConfiguredRedirect? redirect = dvConfiguredRedirect(redirects, raw);
  if (redirect != null && redirect.stored) DVStoredRedirects.current.countHit(raw);
  final bool gone = redirect?.gone ?? false;
  if (redirect != null && !gone) {
    final String target = dvRedirectLocation(redirect.to, req.url.query);
    return Response(redirect.status, headers: Headers()..set('location', target), body: const Stream<List<int>>.empty());
  }

  // dartvel.hosts: the host asked shows a part of the route tree, so `path`
  // is the route the request means and the page is rendered at its own path
  // on the origin of the host that owns it. Without hosts `hosted` is null
  // and every value below is what it always was.
  final DVHosts hosts = DVHosts.fromJson(manifest['hosts']);
  bool isRoute(String p) => dvMatchRoute(p, routeMap.keys) != null;
  final DVHostedRequest? hosted = hosts.isEmpty
      ? null
      : dvHostedRequest(
          hosts,
          host: _requestHost(req),
          rawPath: raw,
          query: req.url.query,
          isRoute: isRoute,
        );
  final String? hostedRedirect = hosted?.redirect;
  if (hostedRedirect != null) {
    return Response(301, headers: Headers()..set('location', hostedRedirect), body: const Stream<List<int>>.empty());
  }
  final String path = hosted?.path ?? _trimmed(raw);
  final String pagePath = hosted?.pagePath ?? path;
  // A tenant's page is at the tenant's address (dartvel.tenancy.siteUrl):
  // its canonical link, Open Graph URL and structured data name it, not the
  // bare site's. This runs inside the request's tenant scope.
  final String? pageSiteUrl =
      hosted?.siteUrl ?? const DVTenants().siteUrl ?? siteUrl;
  // What the server was started with, then the host's own name and
  // description, then dartvel.seo's.
  final DVSiteSeo? started = overrides.site;
  final DVSiteSeo pageSite = hosted == null && started == null
      ? site
      : DVSiteSeo(
          name: started?.name ?? hosted?.siteName ?? site.name,
          description: started?.description ?? hosted?.description ?? site.description,
          image: started?.image ?? site.image,
        );

  // A page of a module switched off at runtime is a path nobody serves: it
  // falls through to the not-found answer below, as an unknown path does.
  final DVPageRequest? routeMatch = dvMatchRoute(path, routeMap.keys, headers: req.headers.singleValueMap, query: req.url.queryParameters);
  final DVPageRequest? matched =
      gone || (routeMatch != null && dvModuleRegistry.disabledOwnerOf(path) != null) ? null : routeMatch;
  if (matched != null) {
    // The template, for the request's span name and metrics, and this
    // render's.
    dvRecordHttpRoute(matched.pattern);
    final DVSpan? render = dvCurrentSpan;
    if (render != null && render.name == 'render page') {
      render
        ..updateName('render ${matched.pattern}')
        ..setAttribute('http.route', matched.pattern);
    }
  }

  // The route's own deferred parts and first-frame images, by the pattern it
  // matched. They depend on the route and never on the data, so they go in
  // whatever part of the head goes first.
  final String preloads = matched == null
      ? ''
      : _preloadsFor(spaRoot).linksFor(matched.pattern, shell: shell);

  // `streaming: shell`: the head goes out before the data exists. Only where
  // nothing about the answer depends on the data -- not a guarded route, whose
  // status does, and not a federated one, which is a redirect.
  if (settings.streamingMode == DVPageStreaming.shell && pageData != null && matched != null) {
    final Map<String, Object?>? route = (routeMap[matched.pattern] as Map?)?.cast<String, Object?>();
    if (route?['guarded'] != true && route?['location'] is! String) {
      final Response? early = _shellFirst(
        shell: shell,
        path: pagePath,
        route: route,
        resolving: (cache ?? _cacheFor(spaRoot, settings, pageStore))
            .resolve(matched, pageData, settings.pageDataMode),
        siteUrl: pageSiteUrl,
        site: pageSite,
        preloads: preloads,
        links: hosted == null ? null : (String html) => hosted.withLinks(html, isRoute: isRoute),
      );
      if (early != null) return early;
    }
  }

  DVPageData? data;
  if (pageData != null && matched != null) {
    data = await (cache ?? _cacheFor(spaRoot, settings, pageStore))
        .resolve(matched, pageData, settings.pageDataMode);
  }
  // A path no route serves asks the not-found route's data function, which
  // may send it on (a dead link with somewhere to go) rather than be the
  // not-found page. Only a redirect is taken from it here: the page it
  // answers otherwise is the not-found page, below.
  if (!gone && pageData != null && matched == null && routeMap.containsKey('/404')) {
    final DVPageData? notFound = await pageData(DVPageRequest(
      path: path,
      pattern: '/404',
      params: const <String, String>{},
      headers: req.headers.singleValueMap,
      query: req.url.queryParameters,
    ));
    if (notFound?.redirect != null) data = notFound;
  }
  final DVPageRedirect? sendOn = data?.redirect;
  if (sendOn != null) {
    return Response(
      sendOn.status.code,
      headers: Headers()
        ..set('location', hosted == null
            ? sendOn.to
            : hosted.publicUrl(Uri.parse(sendOn.to).path, query: Uri.parse(sendOn.to).query))
        ..set('cache-control', sendOn.status.isPermanent ? 'public, max-age=3600' : 'no-store'),
      body: const Stream<List<int>>.empty(),
    );
  }

  Map<String, Object?>? route = matched == null ? null : (routeMap[matched.pattern] as Map?)?.cast<String, Object?>();

  // A federated module's route: the parent answers the path and sends the
  // reader on, and the module serves its own HTML from there. Listed in the
  // sitemap and unanswered, a crawler following the link would get the
  // parent's not-found page; answered and unlisted, nobody would find it.
  final Object? location = route?['location'];
  if (matched != null && location is String) {
    final String target = dvFederatedTarget(location, matched);
    if (target.isNotEmpty) {
      return Response(
        302,
        headers: Headers()..set('location', target),
      );
    }
  }
  // A guarded route, asked for by nobody signed in: sent to the sign-in page
  // with where they were going, as the client's gate would. Rendering it
  // instead served the page the build captured -- the guarded screen and
  // whatever it showed -- to anybody, before Flutter loaded to redirect.
  //
  // Where to is what the application's own guard does, when the build saw it:
  // it opened the route with no session and recorded where the guard sent
  // the browser (`signedOut`). That is the client's answer, so the server
  // gives the same one -- an application with its own sign-in page declares
  // no sign-in route, and its readers were sent a 401 whose body was the
  // splash and "Loading..." (ChopDesk's /desk, Dartvel 3.50.8). A guard that
  // let the browser stay shows signed-out visitors that page in place, and
  // what the build captured there is what they are sent. Otherwise the
  // declared sign-in page, with where they were going; and with neither, the
  // bare shell and a 401.
  final bool guarded = route?['guarded'] == true;
  final Object? signedOutAt = route?['signedOut'];
  final String? guardSent = !guarded || matched == null || signedOutAt is! String
      ? null
      : dvGuardSignedOutLocation(hosted, signedOutAt, matched);
  // The page the build captured for this route is the signed-out screen, so
  // it is the answer for signed-out visitors and nobody else.
  final bool keptInPlace = guardSent != null &&
      Uri.parse(signedOutAt as String).path == dvGuardProbePath(matched!.pattern);
  final bool signedOut = guarded &&
      (data == null || data.visibility == DVPageVisibility.public) &&
      await dvStudioSessionUserId(req) == null;
  if (signedOut && guardSent != null && !keptInPlace) {
    return Response(
      302,
      headers: Headers()
        ..set('location', guardSent)
        ..set('cache-control', 'no-store'),
      body: const Stream<List<int>>.empty(),
    );
  }
  if (signedOut && guardSent == null) {
    final Object? signIn = manifest['signIn'];
    if (signIn is String && signIn.isNotEmpty && signIn != path) {
      final String from = '$path${req.url.hasQuery ? '?${req.url.query}' : ''}';
      return Response(
        302,
        headers: Headers()
          ..set('location', dvHostedSignInLocation(hosted, signIn, from))
          ..set('cache-control', 'no-store'),
        body: const Stream<List<int>>.empty(),
      );
    }
    final String? bareTitle = RegExp(r'<title>(.*?)</title>', dotAll: true).firstMatch(shell)?.group(1)?.trim();
    return _html(dvMinifyHtml(dvRenderRoute(shell: shell, path: pagePath, title: bareTitle ?? pagePath, siteUrl: pageSiteUrl, siteName: pageSite.name ?? bareTitle)), status: 401);
  }
  // A path nothing serves is a 404, and its body is the app's own not-found
  // page (the /404 route the build prerendered), so it arrives as the page
  // the app then takes over in place, like every other page. The bare shell
  // here showed the splash and "Loading..." first (owner, 1 Dec 2026). A
  // Studio page is a route the manifest does not list, so the published
  // ones are asked first; a manifest listing no routes says nothing about
  // what is missing. A 200 here was a soft 404 a crawler indexed as a page.
  final bool missing = gone || matched == null &&
      routeMap.isNotEmpty &&
      !(await publishedRoutes?.call() ?? const <String>{}).contains(path);
  if (missing && data == null) {
    final Object? notFound = routeMap['/404'];
    if (notFound is Map) route = notFound.cast<String, Object?>();
  }
  final String? shellTitle = RegExp(r'<title>(.*?)</title>', dotAll: true).firstMatch(shell)?.group(1)?.trim();
  final String title = route?['title'] is String ? route!['title']! as String : (shellTitle ?? pagePath);
  final List<String> text = <String>[for (final Object? line in (route?['text'] as List?) ?? const <Object?>[]) '$line'];
  // The declared name, and the shell's title only as a last resort: that
  // title is the homepage's, so falling back to it names the site with a
  // sentence in every link preview.
  final String? siteName = pageSite.name ?? shellTitle;

  if (data != null && data.visibility != DVPageVisibility.public) {
    // No description and no image: they describe a page the reader is not
    // being shown.
    final String bare = dvMinifyHtml(dvRenderRoute(shell: shell, path: pagePath, title: shellTitle ?? title, siteUrl: pageSiteUrl, siteName: siteName));
    // Not streamed whatever the declaration says: there is no slow half to
    // wait for, and a refusal is smaller than the chunk framing around it.
    return _html(bare, status: data.visibility == DVPageVisibility.hidden ? 404 : 401);
  }
  // The page as `dartvel build web` renders it, by the same function, from
  // what the build wrote into the manifest. The older fields are for a
  // manifest from before it carried the page.
  final Object? routePage = route?['page'];
  // The not-found page keeps its own head: a missing path is not a place in
  // the site, so its canonical and breadcrumbs do not echo the path asked
  // for (which also made /__studio/... read differently from any other
  // missing path). Only its body is marked with the address in the bar.
  // A guarded route's captured page is its signed-out screen
  // (keptInPlace): a reader who is signed in is not sent it.
  // The captured page, saying this visitor's values where the build drew the
  // capture answers' sample (capture_answers_serving.dart).
  // A guarded route asked for by somebody signed in: the page the build
  // captured with its stand-in session, saying this visitor's values (the
  // session is read again as them too), or the app shell -- never the
  // signed-out screen and never source text (guarded_capture.dart in
  // dartvel_cli).
  final bool signedInGuarded = guarded && !signedOut && matched != null;
  final DVRoutePage? capturedPage = routePage is Map
      ? await _sayingVisitors(req, manifest, DVRoutePage.fromJson(routePage.cast<String, Object?>()),
          signedIn: signedInGuarded && !keptInPlace)
      : null;
  DVRoutePage? manifestPage = capturedPage != null && !(keptInPlace && !signedOut)
      ? capturedPage
      : null;
  if (signedInGuarded && data == null && (manifestPage?.html?.trim().isEmpty ?? true)) {
    manifestPage = _signedInShell(
      routeMap,
      pattern: matched.pattern,
      path: pagePath,
      route: route,
      page: capturedPage ?? DVRoutePage(route: matched.pattern, title: title, siteUrl: pageSiteUrl, siteName: siteName),
    );
  }
  final bool notFoundPage = missing && data == null && manifestPage != null;
  // A form in the data's document is drawn with this request's parts: its
  // stamp, and what a refused post left (DVDocumentFormState).
  final String page = await dvWithDocumentForms(data?.hasForm ?? false, pagePath, () => data == null && manifestPage != null
      ? dvRenderRoutePage(shell, notFoundPage ? manifestPage.at(manifestPage.route, siteUrl: hosted?.siteUrl ?? const DVTenants().siteUrl) : manifestPage.at(pagePath, siteUrl: hosted?.siteUrl ?? const DVTenants().siteUrl),
          documentPath: notFoundPage ? pagePath : null,
          onUncaptured: (String r) => stderr.writeln('dartvel: $r has no captured page; serving its source text'))
      : data == null
      ? dvRenderRoute(shell: shell, path: pagePath, title: title, text: text, siteUrl: pageSiteUrl, siteName: siteName, description: pageSite.description, image: pageSite.image)
      : dvRenderPage(shell: shell, path: pagePath, data: data, siteUrl: pageSiteUrl, siteName: siteName, description: pageSite.description, image: pageSite.image,
          // The route's manifest entry: its hreflang alternates, robots and
          // schema type, which the data does not carry.
          route: capturedPage != null ? capturedPage.at(pagePath, siteUrl: hosted?.siteUrl ?? const DVTenants().siteUrl) : null));
  // On a mounted host a link to a route outside the mount is that route's
  // URL on the host that owns it; left a path, it names a page this host
  // does not have.
  final String hostLinked = hosted?.withLinks(page, isRoute: isRoute) ?? page;
  // Interface text changed in Studio, in place of what the build captured.
  final String linked =
      await DVInterfaceText.served?.translatePage(hostLinked) ?? hostLinked;
  final Response answer = _html(dvMinifyHtml(dvWithPreloads(linked, preloads)), status: gone ? 410 : missing ? 404 : 200, streaming: settings.streaming);
  // A sign-in screen at a private address: nothing for a search engine to
  // keep, and the address's real content is not its to see.
  if (keptInPlace && signedOut) answer.headers.set('x-robots-tag', 'noindex, nofollow');
  // Somebody's own page: no shared cache keeps it, and no browser stores it.
  if (signedInGuarded) answer.headers.set('cache-control', 'private, no-store');
  return answer;
}

/// [page] saying [req]'s visitor's values: the manifest's capture answers
/// read again as that visitor, and lined up with the sample's. [signedIn]
/// (a guarded route's page, captured signed in) reads the session the build
/// signed in with (`captureSession`) as the visitor too; a public page never
/// asks who is reading it.
Future<DVRoutePage> _sayingVisitors(Request req, Map<String, Object?> manifest, DVRoutePage page, {bool signedIn = false}) async {
  if (!(page.html?.contains('data-dv-data') ?? false)) return page;
  final Object? sample = manifest['captureAnswers'];
  final Object? session = manifest['captureSession'];
  final Map<String, Object?> answers = <String, Object?>{
    if (sample is Map) ...sample.cast<String, Object?>(),
    if (signedIn && session is Map) ...session.cast<String, Object?>(),
  };
  if (answers.isEmpty) return page;
  final Map<String, Object?>? read = await dvReadCaptureAnswers(req, answers);
  return read == null ? page : page.saying(answers, read);
}

/// The app shell a signed-in reader is sent for a guarded route with no page
/// captured signed in: [page]'s head, with the signed-in pages of [routeMap]
/// as links, the route's declared title and its description as the document
/// (dvGuardedShellDocument), and no source text.
DVRoutePage _signedInShell(
  Map<String, Object?> routeMap, {
  required String pattern,
  required String path,
  required Map<String, Object?>? route,
  required DVRoutePage page,
}) {
  String? declared(Object? entry) {
    if (entry is! Map) return null;
    final Object? title = entry['title'];
    if (title is String && title.trim().isNotEmpty) return title;
    final Object? own = entry['page'];
    return own is Map && own['title'] is String ? own['title']! as String : null;
  }

  final Map<String, String> titles = <String, String>{};
  final List<String> guarded = <String>[];
  routeMap.forEach((String key, Object? entry) {
    if (entry is! Map || entry['guarded'] != true) return;
    guarded.add(key);
    final String? title = declared(entry);
    if (title != null) titles[key] = title;
  });
  final Map<String, Object?> json = page.toJson()
    ..['route'] = pattern
    ..['html'] = dvGuardedShellDocument(
      route: path,
      title: declared(route) ?? page.title,
      description: page.description,
      navigation: dvSignedInNavigation(guarded: guarded, titles: titles),
    )
    ..['text'] = const <String>[];
  return DVRoutePage.fromJson(json);
}

/// The page for [path] as three writes, the first before the data: the
/// rendering is [dvShellFirstChunks]', shared with `dartvel dev --release`, and
/// this is the response around it. Null when the shell has no head to split,
/// and the caller falls back to waiting for the data.
Response? _shellFirst({
  required String shell,
  required String path,
  required Map<String, Object?>? route,
  required Future<DVPageData?> resolving,
  required String? siteUrl,
  required DVSiteSeo site,
  required String preloads,
  String Function(String html)? links,
}) {
  final String? shellTitle = RegExp(r'<title>(.*?)</title>', dotAll: true).firstMatch(shell)?.group(1)?.trim();
  final String title = route?['title'] is String ? route!['title']! as String : (shellTitle ?? path);
  final Stream<String>? chunks = dvShellFirstChunks(
    shell: shell,
    path: path,
    title: title,
    text: <String>[for (final Object? line in (route?['text'] as List?) ?? const <Object?>[]) '$line'],
    refusedTitle: shellTitle ?? title,
    resolving: resolving,
    siteUrl: siteUrl,
    siteName: site.name ?? shellTitle,
    description: site.description,
    image: site.image,
    preloads: preloads,
    routePage: route?['page'] is Map ? DVRoutePage.fromJson((route!['page']! as Map).cast<String, Object?>()).at(path, siteUrl: siteUrl) : null,
  );
  if (chunks == null) return null;

  return Response(
    200,
    headers: Headers()
      ..set('content-type', 'text/html; charset=utf-8')
      ..set('cache-control', 'no-store'),
    isStream: true,
    // Each chunk is whole tags, so a link is never split across two.
    body: (links == null ? chunks : chunks.map(links)).map<List<int>>(utf8.encode),
  );
}

Response _html(String page, {int status = 200, bool streaming = false}) {
  final headers = Headers()
    ..set('content-type', 'text/html; charset=utf-8')
    ..set('cache-control', 'no-store');
  if (!streaming) {
    return Response(status, headers: headers, body: Stream<List<int>>.value(utf8.encode(page)));
  }
  // The head as its own write, so the title is on the wire before the body
  // is. `isStream` is what makes that survive the trip out: the runtime
  // gathers the whole body of anything it is not told is a stream and sends
  // it with a content-length, which puts the split back together again and
  // leaves the setting doing nothing.
  return Response(
    status,
    headers: headers,
    isStream: true,
    body: Stream<List<int>>.fromIterable(
      <List<int>>[for (final String chunk in dvPageChunks(page)) utf8.encode(chunk)],
    ),
  );
}

/// Escape a prerendered value for interpolation into HTML.
///
/// `HtmlEscape` covers `&`, `<`, `>`, `"` and `'`, which is the whole set that
/// matters for both element text and an attribute value.
String _escape(String value) => const HtmlEscape().convert(value);

final Map<String, DVRenderedPageCache> _documents = {};

Future<Response> _cachedSsrFallback(
  Request req,
  String spaRoot, {
  DVPageDataResolver? pageData,
  DVPageDataCache? cache,
  DVCacheAdapter? pageStore,
  Future<Set<String>> Function()? publishedRoutes,
  required _Overrides overrides,
}) async {
  Future<Response> render() {
    _ssrRenders++;
    return _handleSsrFallback(
    req,
    spaRoot,
    pageData: pageData,
    cache: cache,
    pageStore: pageStore,
    publishedRoutes: publishedRoutes,
    overrides: overrides,
  );
  }
  // An address a redirect saved in Studio answers is never served a page
  // kept from before it was saved (read from the kept copy).
  if ((await DVStoredRedirects.current.all()).containsKey(_rawPath(req))) return render();
  Object? manifest;
  try {
    manifest = dvSiteJson(spaRoot, 'dartvel_routes.json');
  } on FormatException {
    return render();
  }
  final routes = manifest is Map ? manifest['routes'] : null;
  // With dartvel.hosts the route is the one the host maps the path to, and
  // the host decides the document: kept per effective host, which is not
  // always the Host header -- behind a trusted proxy it is the forwarded one.
  final DVHosts hosts =
      DVHosts.fromJson(manifest is Map ? manifest['hosts'] : null);
  final String? effectiveHost = hosts.isEmpty ? null : _requestHost(req);
  final path = hosts.isEmpty
      ? (req.url.path == '/'
          ? '/'
          : req.url.path.replaceAll(RegExp(r'/+$'), ''))
      : dvHostedRequest(
          hosts,
          host: effectiveHost,
          rawPath: _rawPath(req),
          isRoute: (_) => false,
        ).path;
  final matched = routes is Map
      ? dvMatchRoute(path, routes.keys.cast<String>())
      : null;
  final route = matched == null ? null : routes[matched.pattern];
  final headers = req.headers.singleValueMap;
  if (!dvMayCacheRenderedPage(
    req.method,
    headers,
    route is Map ? route : null,
    staticContent: dvPageResolverIsStatic(pageData, matched?.pattern),
  )) {
    return render();
  }
  // A directory can be replaced in place; its content hashes change the key.
  final stamp = [
    spaRoot,
    dvSiteHash(spaRoot, 'index.html'),
    dvSiteHash(spaRoot, 'dartvel_routes.json'),
    dvSiteHash(spaRoot, dvRoutePreloadsFile),
    if (!DVOffSwitches.current.isEmpty) 'off=${DVOffSwitches.current.describe()}',
    if (hosts.isNotEmpty) 'host=${hosts.matchOrPrimary(effectiveHost).origin}',
    // A server started with its own settings or site name renders other
    // bytes from the same build.
    if (overrides.settings case final DVWebServerSettings settings) 'server=${jsonEncode(settings.toJson())}',
    if (overrides.site case final DVSiteSeo site) 'site=${jsonEncode(site.toJson())}',
  ].join('|');
  // Nothing in a kept page's render reads the query (no data resolver runs
  // for it), so every query is the one document, click ids included.
  final key = dvRenderedPageKey(stamp, req.url, headers, pageReadsQuery: false);
  final documents = _documents.putIfAbsent(
    spaRoot,
    () => DVRenderedPageCache(),
  );
  DVRenderedPage? kept = documents.get(key);
  if (kept == null) {
    final generation = dvRenderedPagesGeneration;
    final response = await render();
    if (response.status != 200 ||
        response.headers.has('set-cookie') ||
        (response.headers.get('content-type') ?? '')
                .split(';')
                .first
                .trim()
                .toLowerCase() !=
            'text/html') {
      return response;
    }
    final bytes = await response.body?.bytes() ?? <int>[];
    final keptHeaders = {
      ...response.headers.singleValueMap,
      ...dvRenderedPageHeaders(bytes),
    };
    documents.put(
      key,
      bytes,
      keptHeaders,
      status: response.status,
      generation: generation,
    );
    kept = DVRenderedPage(bytes, keptHeaders);
  }
  final notModified = dvRenderedPageNotModified(
    req.headers.get('if-none-match'),
    kept.headers['etag']!,
  );
  return Response(
    notModified ? 304 : 200,
    headers: Headers(kept.headers),
    body: notModified
        ? const Stream<List<int>>.empty()
        : Stream<List<int>>.value(kept.bytes),
  );
}

/// The request's path with a leading `/`, `/` when empty.
String _rawPath(Request req) => req.url.path.isEmpty
    ? '/'
    : (req.url.path.startsWith('/') ? req.url.path : '/${req.url.path}');

/// [raw] without trailing slashes, as a route is matched.
String _trimmed(String raw) => raw == '/' ? '/' : raw.replaceAll(RegExp(r'/+$'), '');

/// The host [req] was made for: `X-Forwarded-Host` from a peer
/// `dartvel.server.trustedProxies` trusts, `Host` otherwise. The trust is
/// the client-address resolver's, so there is one list of trusted proxies.
String? _requestHost(Request req) {
  final List<String> forwarded = req.headers.getAll('x-forwarded-host').toList();
  return dvEffectiveHost(
    host: req.headers.get('host'),
    forwardedHost: forwarded.isEmpty ? null : forwarded.join(','),
    peerIsTrustedProxy: DVClientAddress.current.peerIsTrusted(req),
  );
}

/// Where a signed-out request for a guarded route goes: the sign-in page,
/// at its public URL when the site has hosts -- it may be on another host
/// from the one asked.
/// Configures [DVSiteAddress] from the build's manifest at [spaRoot]
/// (`dartvel.seo.siteUrl`), so code that writes an absolute link -- a feed
/// -- uses the address the pages' canonical links use. Leaves it unset when
/// the build named none.
void dvConfigureSiteAddress(String spaRoot) {
  try {
    final Object? manifest = dvSiteJson(spaRoot, 'dartvel_routes.json');
    final Object? siteUrl = manifest is Map ? manifest['siteUrl'] : null;
    if (siteUrl is String) DVSiteAddress.configure(siteUrl);
  } on FormatException {
    return;
  }
}

/// `/robots.txt` and `/sitemap.xml` for the host asked, when the site's
/// manifest declares `dartvel.hosts`; null for any other path, and for a
/// site without hosts, whose files are served as they were built.
///
/// The build writes one sitemap listing every page's public URL. Each host
/// is answered with the entries on its own origin and on the wildcard hosts
/// it lists, and a robots.txt naming its own sitemap and, on a wildcard host,
/// the one that lists it too (dvHostSiteFileFor). A host that serves no route at all -- a wildcard label
/// nothing is published under -- has neither. An unknown host is the
/// primary, as it is for pages.
///
/// [sitemapEntries] are the pages written after the build (a blog's posts):
/// they are added to the built sitemap on the site's own `siteUrl`, before
/// anything per host or per tenant is worked out, so they are treated exactly
/// as the built entries are. The request's Host never decides the address.
Future<Response?> dvHostSiteFile(Request req, String spaRoot,
    {Iterable<DVSitemapSource> sitemapEntries = const <DVSitemapSource>[]}) async {
  final String path = _rawPath(req);
  if (path != '/robots.txt' && path != '/sitemap.xml') return null;
  final Object? manifest;
  try {
    manifest = dvSiteJson(spaRoot, 'dartvel_routes.json');
  } on FormatException {
    return null;
  }
  if (manifest is! Map) return null;
  final Object? siteUrl = manifest['siteUrl'];
  final String? built = dvSiteText(spaRoot, 'sitemap.xml');
  // A module switched off at runtime has its pages answered as missing, so
  // its entries -- written into the sitemap by the build, or live -- are
  // left out until it is on again.
  final bool moduleOff = path == '/sitemap.xml' &&
      dvModuleRegistry.routeOwners.values.toSet().any((String id) => !dvModuleRegistry.isEnabled(id));
  final bool live = (sitemapEntries.isNotEmpty || moduleOff) && built != null && siteUrl is String && siteUrl.isNotEmpty;
  String? sitemap = live
      ? await dvSitemapWithLive(built, origin: siteUrl, sources: sitemapEntries)
      : built;
  if (moduleOff && sitemap != null) {
    sitemap = dvSitemapWithout(sitemap, (String page) => dvModuleRegistry.disabledOwnerOf(page) != null);
  }
  final DVHosts hosts = DVHosts.fromJson(manifest['hosts']);
  if (hosts.isEmpty) {
    return dvWithRequestTenant(req, () async {
      final Response? tenant = _tenantSiteFile(path, siteUrl, spaRoot, sitemap: sitemap);
      if (tenant != null || !live || path != '/sitemap.xml') return tenant;
      return Response.text(
        sitemap!,
        headers: Headers()
          ..set('content-type', 'application/xml; charset=utf-8')
          ..set('cache-control', 'public, no-cache'),
      );
    });
  }
  final Object? routes = manifest['routes'];
  final DVHostSiteFile? file = dvHostSiteFileFor(
    hosts,
    host: _requestHost(req),
    path: path,
    patterns: routes is Map ? routes.keys.map((Object? k) => '$k') : const <String>[],
    robots: dvSiteText(spaRoot, 'robots.txt'),
    sitemap: sitemap,
  );
  if (file == null) return null;
  return Response.text(
    file.body,
    status: file.status,
    headers: Headers()
      ..set('content-type', file.contentType)
      ..set('cache-control', file.status == 200 ? 'public, no-cache' : 'no-store'),
  );
}

/// The built robots.txt or sitemap at the current tenant's address
/// (`dartvel.tenancy.siteUrl`), or null for the site itself and a tenant
/// with no address, which are served the file as it was built. The build
/// writes the site's origin into both; a tenant's crawler is sent to the
/// tenant's pages.
Response? _tenantSiteFile(String path, Object? siteUrl, String spaRoot, {String? sitemap}) {
  final String? tenantUrl = const DVTenants().siteUrl;
  final Uri? site = siteUrl is String ? Uri.tryParse(siteUrl) : null;
  if (tenantUrl == null || site == null || !site.hasAuthority) return null;
  final String? built =
      path == '/robots.txt' ? dvSiteText(spaRoot, 'robots.txt') : sitemap ?? dvSiteText(spaRoot, 'sitemap.xml');
  if (built == null) return null;
  // The origin only where a URL starts with it: `https://example.com/` and
  // the bare origin at the end of a line or tag.
  final String body = built.replaceAllMapped(
      RegExp('${RegExp.escape(site.origin)}(?=[/<"\\s]|\$)'),
      (Match _) => tenantUrl);
  return Response.text(
    body,
    headers: Headers()
      ..set('content-type', path == '/robots.txt'
          ? 'text/plain; charset=utf-8'
          : 'application/xml; charset=utf-8')
      ..set('cache-control', 'public, no-cache'),
  );
}

/// The site's shell as this process serves it: with the runtime off switches
/// (`DARTVEL_OFF`) applied, so every page rendered from it -- streamed,
/// refused, not found or whole -- is a document with those switches off.
/// Nothing off is the shell itself.
String? _servedShell(String spaRoot) => _served(spaRoot, 'index.html');

/// What [_served] last made for each file, by the text and switches it was
/// made from: the switches are fixed for the process and the text is kept
/// per content hash, so this is worked out once per build and not per
/// request.
final Map<String, (String, DVOffSwitches, String)> _servedFiles = <String, (String, DVOffSwitches, String)>{};

String? _served(String spaRoot, String path) {
  final String? text = dvSiteText(spaRoot, path);
  final DVOffSwitches off = DVOffSwitches.current;
  if (text == null || off.isEmpty) return text;
  final String key = '$spaRoot|$path';
  final (String, DVOffSwitches, String)? kept = _servedFiles[key];
  if (kept != null && identical(kept.$1, text) && identical(kept.$2, off)) return kept.$3;
  final String made = off.document(text);
  _servedFiles[key] = (text, off, made);
  return made;
}

/// An HTML file of the site asked for by its own name (`/index.html`), with
/// the off switches applied as every rendered page has them; null when
/// nothing is off or the request is for anything else, and the file is
/// served as it was built.
Future<Response?> dvOffSwitchedSiteHtml(Request req, String spaRoot) async {
  if (DVOffSwitches.current.isEmpty) return null;
  if (req.method != 'GET' && req.method != 'HEAD') return null;
  final String? path = dvAssetPath(req.url.path);
  if (path == null || !path.toLowerCase().endsWith('.html')) return null;
  final String? page = _served(spaRoot, path);
  if (page == null) return null;
  final Response response = _html(page);
  return req.method == 'GET'
      ? response
      : Response(response.status, headers: response.headers, body: const Stream<List<int>>.empty());
}

/// What the server logs about its off switches when it starts: which are
/// off, and each name `DARTVEL_OFF` gave that is not a switch. Nothing for
/// nothing set.
List<String> dvOffSwitchesLog(DVOffSwitches off) => <String>[
      if (!off.isEmpty) 'dartvel: off switches ($dvOffVariable): ${off.describe()}',
      for (final String name in off.unknown)
        'dartvel: $dvOffVariable names "$name", which is not a switch; known: '
            '${(DVOffSwitches.known.toList()..sort()).join(', ')}, ${DVOffSwitches.modulePrefix}<id>',
    ];

int _ssrRenders = 0;

/// How many pages the server-rendering fallback has rendered rather than
/// answered from its cache, for a test to tell the two apart.
@visibleForTesting
int get dvSsrRenderCount => _ssrRenders;

/// What warming the rendered-page cache did.
final class DVCacheWarmResult {
  const DVCacheWarmResult({required this.pages, required this.paths, required this.elapsed, this.switchedOff = false});

  /// Documents rendered into the cache: one per path and request shape.
  final int pages;

  /// The paths warmed, in the order they were.
  final List<String> paths;
  final Duration elapsed;

  /// Whether `DARTVEL_OFF=cache-warm` meant nothing was done.
  final bool switchedOff;

  /// The line the server logs.
  String describe() => switchedOff
      ? 'dartvel: cache warm: off ($dvOffVariable)'
      : 'dartvel: cache warm: $pages pages in ${elapsed.inMilliseconds} ms';
}

/// Fills the rendered-page cache with the site's static pages, so the first
/// visitor of each gets a kept page instead of waiting for it to render.
///
/// Each route the manifest lists with no parameters, which the cache may
/// keep at all (not guarded, not `cache: false`, not federated, no data
/// read for it: [dvMayCacheRenderedPage]), is asked for as a visitor asks
/// for it: at [origin] (the address the server is bound to, which every
/// request URL is built on), on the host the manifest's `siteUrl` names,
/// with no cookie. Once without Accept-Language, as crawlers ask, and once
/// more with the site's default locale when its pages declare alternates
/// (`dartvel.i18n`). One at a time, [delay] apart, so it never competes with
/// real requests for long; [stopped] ends it (the server shutting down).
/// Nothing when `DARTVEL_OFF` has `cache-warm`.
Future<DVCacheWarmResult> dvWarmRenderedPages(
  String spaRoot, {
  required Uri origin,
  DVPageDataResolver? pageData,
  DVCacheAdapter? pageStore,
  Future<Set<String>> Function()? publishedRoutes,
  Duration delay = const Duration(milliseconds: 50),
  bool Function()? stopped,
}) async {
  final Stopwatch clock = Stopwatch()..start();
  if (DVOffSwitches.current.isOff(DVOffSwitches.cacheWarm)) {
    return DVCacheWarmResult(pages: 0, paths: const <String>[], elapsed: clock.elapsed, switchedOff: true);
  }
  Object? manifest;
  try {
    manifest = dvSiteJson(spaRoot, 'dartvel_routes.json');
  } on FormatException {
    manifest = null;
  }
  final Object? routes = manifest is Map ? manifest['routes'] : null;
  if (routes is! Map) return DVCacheWarmResult(pages: 0, paths: const <String>[], elapsed: clock.elapsed);
  final String? siteUrl = (manifest as Map)['siteUrl'] as String?;
  final Uri? site = siteUrl == null ? null : Uri.tryParse(siteUrl);
  final String? host = site == null || site.host.isEmpty ? null : (site.hasPort ? '${site.host}:${site.port}' : site.host);

  // The default locale: the alternate a page names as x-default.
  String? locale;
  for (final Object? entry in routes.values) {
    final Object? page = entry is Map ? entry['page'] : null;
    if (page is! Map) continue;
    final DVRoutePage parsed = DVRoutePage.fromJson(page.cast<String, Object?>());
    for (final MapEntry<String, String> alternate in parsed.alternates.entries) {
      if (alternate.value == parsed.defaultAlternate) locale = alternate.key;
    }
    if (locale != null) break;
  }
  final List<Map<String, String>> shapes = <Map<String, String>>[
    <String, String>{'host': ?host},
    if (locale != null) <String, String>{'host': ?host, 'accept-language': locale},
  ];

  int pages = 0;
  final List<String> paths = <String>[];
  for (final MapEntry<Object?, Object?> entry in routes.entries) {
    final String path = '${entry.key}';
    final Object? route = entry.value;
    if (!path.startsWith('/') || path.contains(':') || path.contains('*')) continue;
    if (!dvMayCacheRenderedPage('GET', const <String, String>{}, route is Map ? route : null,
        staticContent: dvPageResolverIsStatic(pageData, path))) {
      continue;
    }
    bool warmed = false;
    for (final Map<String, String> headers in shapes) {
      if (stopped?.call() ?? false) {
        return DVCacheWarmResult(pages: pages, paths: paths, elapsed: clock.elapsed);
      }
      try {
        final Response response = await dvServePage(
          Request(method: 'GET', url: origin.replace(path: path), headers: Headers(headers), bodyStream: const Stream<List<int>>.empty()),
          spaRoot,
          pageData: pageData,
          pageStore: pageStore,
          publishedRoutes: publishedRoutes,
        );
        await response.body?.bytes();
        if (response.status == 200) {
          pages++;
          warmed = true;
        }
      } on Object catch (error) {
        // A page that cannot be rendered now is rendered on request, as it
        // always was; warming never stops the server.
        stderr.writeln('dartvel: cache warm: $path not warmed (${error.runtimeType})');
      }
      if (delay > Duration.zero) await Future<void>.delayed(delay);
    }
    if (warmed) paths.add(path);
  }
  return DVCacheWarmResult(pages: pages, paths: paths, elapsed: clock.elapsed);
}
