/// `dartvel build web-server` — the same pages, decided per request.
///
/// `dartvel build web` writes a file per route: head tags, page text, sitemap,
/// robots, all fixed at build time. That is right for a static host and wrong
/// the moment a page depends on something that changes. A model-backed page is
/// stale the instant it is written, and a parameterised route cannot be
/// written at all — `/post/:id` is a shape, not a document.
///
/// This target produces the same pages from the same pieces, on request. What
/// differs is *when*, not *what*: the bundle carries no per-route HTML, and
/// the server carries a manifest it can build one from for any path it is
/// asked for.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dartvel_core/framework.dart' show DVRenderedPageCache, DVRenderedPage, dvRenderedPagesGeneration, dvMayCacheRenderedPage, dvRenderedPageKey, dvRenderedPageHeaders, dvRenderedPageNotModified, dvPageResolverIsStatic;

import 'package:dartvel_core/dartvel.dart' show DVRoutePage, dvMinifyHtml, dvRenderRoutePage, DVCacheAdapter, DVImageVariants, DVPageData, DVPageDataCache, DVPageDataMode, DVPageDataResolver, DVPageRequest, DVPageVisibility, DVSiteSeo, DVWebServerSettings, dvFederatedTarget, dvGlobalPrivacyControl, dvMatchRoute, dvPageChunks, dvRenderPage, dvRenderRoute, dvWithPrivacyOptOut, dvWithRequestTenant;
// dartvel.hosts, decided by the same core functions the deployed server uses.
import 'package:dartvel_core/dartvel.dart'
    show
        DVClientAddress,
        DVHostSiteFile,
        DVHostedRequest,
        DVHosts,
        DVHostsParse,
        dvEffectiveHost,
        dvHostSiteFileFor,
        dvHostedRequest;
// Shell-first streaming and each route's preloads, through the same core
// functions the deployed server uses.
import 'package:dartvel_core/dartvel.dart'
    show
        DVPageStreaming,
        DVRoutePreloads,
        dvRoutePreloadsFile,
        dvShellFirstChunks,
        dvWithPreloads;
import 'package:dartvel_core/dartvel.dart' as core
    show
        DVPageRedirect,
        dvGuardProbePath,
        dvGuardSignedOutLocation,
        DVHostRedirect,
        DVHostRedirectAnswer,
        dvHostRedirectAnswer,
        dvRedirectLocation,
        DVSessionAuthentication,
        DVSessionAuthenticationResult,
        dvHostedSignInLocation,
        DVConfiguredRedirect,
        dvConfiguredRedirect,
        DVStoredRedirects,
        DVAdminServer,
        DVInterfaceText,
        DVModelDataApi,
        DVPublishedPages,
        dvDefaultSecurityHeaders,
        Headers,
        Request,
        Response,
        dvModelDataPath,
        dvPublishedPagesPath;
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:shelf_static/shelf_static.dart';

import 'admin_mount.dart';
import 'admin_serving.dart';

export 'package:dartvel_core/dartvel.dart' show DVPageData, DVPageDataCache, DVPageDataMode, DVPageDataResolver, DVPageRequest, DVPageVisibility, DVSiteSeo, DVWebServerSettings, dvMatchRoute, dvRenderPage, dvRenderRoute, dvRouteParams;



/// What a web-server build writes, as against a static one.
class DVWebServerPlan {
  const DVWebServerPlan({
    required this.writesPerRouteHtml,
    required this.writesManifest,
    required this.writesSitemap,
    required this.writesRobots,
  });

  /// False. The server writes those, which is the whole point.
  final bool writesPerRouteHtml;

  /// True. It is what the server builds pages from.
  final bool writesManifest;

  /// Both are one document that does not vary by request, so generating them
  /// per fetch would be work for nothing.
  final bool writesSitemap;
  final bool writesRobots;
}

DVWebServerPlan dvWebServerPlan({required List<String> routes}) =>
    const DVWebServerPlan(
      writesPerRouteHtml: false,
      writesManifest: true,
      writesSitemap: true,
      writesRobots: true,
    );

/// The manifest the server reads.
///
/// Every route, including the parameterised ones a static build has to skip:
/// the server can serve `/post/:id` and the file writer cannot, which is the
/// difference this target exists for.
String dvWebServerManifest({
  required List<String> routes,
  required Map<String, String> titles,
  required Map<String, List<String>> text,
  required String? siteUrl,
  DVWebServerSettings server = const DVWebServerSettings(),
  DVSiteSeo site = const DVSiteSeo(),
  Map<String, String> federated = const <String, String>{},
  Set<String> guarded = const <String>{},
  Map<String, String> signedOut = const <String, String>{},
  Set<String> uncached = const <String>{},
  String? signIn,
  Map<String, DVConfiguredRedirectDeclaration> redirects = const <String, DVConfiguredRedirectDeclaration>{},
  DVImageVariants? images,
  Map<String, DVRoutePage> pages = const <String, DVRoutePage>{},
  DVHosts hosts = DVHosts.none,
}) =>
    const JsonEncoder.withIndent('  ').convert(<String, Object?>{
      'siteUrl': siteUrl,
      // dartvel.hosts: which host shows which part of the route tree. Absent
      // when none are declared, and the server then serves as it always did.
      if (hosts.isNotEmpty) 'hosts': hosts.toJson(),
      // dartvel.hosts entries that only redirect, answered before anything.
      if (hosts.redirectHosts.isNotEmpty) 'hostRedirects': hosts.redirectsToJson(),
      // Where the server sends somebody signed out who asked for a guarded
      // route: the sign-in page the client's gate sends them to.
      if (signIn != null) 'signIn': signIn,
      // dartvel.redirects, answered by the server before anything else.
      if (redirects.isNotEmpty)
        'redirects': <String, Object?>{
          for (final MapEntry<String, DVConfiguredRedirectDeclaration> r in redirects.entries)
            r.key: <String, Object?>{'to': r.value.to, 'status': r.value.status},
        },
      // dartvel.images, for the server's /_dartvel/image: the widths it may
      // resize to and the hosts it may fetch from. Absent when the build has
      // no variants, and the server then answers that address like any other.
      if (images != null && images.isActive) 'images': images.toJson(),
      // What dartvel.seo declared about the site. The server has no pubspec
      // to read, and rendering a route replaces the head block the build
      // wrote -- so anything not carried here is dropped from every page.
      // Omitted entirely when nothing was declared: an empty object reads as
      // a declaration that says nothing, which is a different thing.
      if (!site.isEmpty) 'site': site.toJson(),
      'server': server.toJson(),
      'routes': <String, Object?>{
        for (final String route in routes)
          route: <String, Object?>{
            'title': titles[route],
            'text': text[route] ?? const <String>[],
            // `streaming: shell` sends a route's head before its data, and a
            // status cannot follow a 200. A guarded route's answer depends on
            // the request, so the server has to know before it sends
            // anything. Absent rather than false, so a manifest from before
            // the marker reads the same for every unguarded route.
            if (guarded.contains(route)) 'guarded': true,
            // Where the application's own guard sent a browser with no session
            // when the build opened the route (dvProbeSignedOut): the server
            // sends a signed-out request there, or, when it is the route
            // itself, sends the screen the build captured there.
            if (guarded.contains(route) && signedOut[route] != null) 'signedOut': signedOut[route],
            if (uncached.contains(route)) 'cache': false,
            // The page as `dartvel build web` renders it: head, structured
            // data, icon and the captured document. The server renders the
            // same thing from it, with the same function.
            if (pages[route] != null) 'page': pages[route]!.toJson(),
          },
        // A federated module's routes, and where each answers. The
        // specification asks for a micro-site that serves its own HTML while
        // still appearing in the parent's index and sitemap, so the parent
        // answers the path and sends the reader on rather than rendering a
        // page it does not have. The presence of a location is what says so,
        // which is why the parent's own routes carry none.
        for (final MapEntry<String, String> mounted in federated.entries)
          mounted.key: <String, Object?>{'location': mounted.value},
      },
    });

String dvServeRoute({
  required String shell,
  required String path,
  required Map<String, String> routes,
  required Map<String, List<String>> text,
  required String? siteUrl,
  String? description,
  String? image,
  String? siteName,
  // The route [path] shows, when it is not [path] itself: a host of
  // dartvel.hosts renders a route at its own path on its own origin.
  String? route,
}) {
  final DVPageRequest? matched = dvMatchRoute(route ?? path, routes.keys);
  final String title = (matched == null ? null : routes[matched.pattern]) ?? siteName ?? path;
  return dvRenderRoute(
    shell: shell,
    path: path,
    title: title,
    text: matched == null ? const <String>[] : (text[matched.pattern] ?? const <String>[]),
    siteUrl: siteUrl,
    description: description,
    image: image,
    siteName: siteName,
  );
}

List<String> dvWebServerStaleFiles({required List<String> present}) =>
    present
        .where((String path) =>
            path.endsWith('/index.html') && path != 'index.html')
        .toList();

/// The server `dartvel build web-server` is for.
///
/// The static target prerenders a file per route. This one keeps one shell and
/// assembles the page when it is asked for, so a route's title, canonical and
/// crawler-visible text are computed per request rather than baked in.
///
/// Written because `dvServeRoute` had no caller: the build wrote a manifest,
/// deleted the static files it would otherwise have shadowed, and left
/// nothing that read either. `dartvel dev --release` fell through to files the same
/// build had just removed.
///
/// Assets are served from disk. Anything that is not a file on disk is a
/// route, including paths no route matches — a single-page application owns
/// its own not-found page, and returning the server's would replace it with a
/// blank one.
///
/// [streaming] overrides what the build declared: true is the head written
/// ahead of the body, false one write. Left null, the declaration decides,
/// `shell` included -- the head sent before the data, through the same
/// [dvShellFirstChunks] the deployed server uses, so the page previewed is
/// the page served.
Handler dvWebServerHandler({
  required String webRoot,
  String? description,
  String? image,
  String? siteName,
  DVPageDataResolver? pageData,
  DVPageDataMode? pageDataMode,
  Duration? cacheTtl,
  Duration? staleFor,
  bool? streaming,
  DVCacheAdapter? pageStore,
  // Studio's mount. Null is no Studio at all, which is what a release build
  // that never asked for one gets: not a disabled route, no route. Given
  // with no [adminServer], the mount is hidden: nothing under it is ever a
  // file.
  DVAdminMount? admin,
  // Studio: its pages, its API and its code, answered by the same server the
  // web-server binary mounts, which decides who reaches any of it.
  core.DVAdminServer? adminServer,
  // The page documents Studio published, which a web-server build's app
  // reads from /_dartvel/pages.
  core.DVPublishedPages? publishedPages,
  // The data API of the models designed in Studio, at /_dartvel/data.
  core.DVModelDataApi? modelData,
  // What every response carries unless it set its own: the binary's set, so
  // the preview answers as production does (cross-origin isolation included).
  Map<String, String> securityHeaders = core.dvDefaultSecurityHeaders,
}) {
  // The pages this serves carry the interface text changed in Studio.
  core.DVInterfaceText.served = adminServer?.api.interfaceText;
  final manifestFile = File(p.join(webRoot, 'dartvel_routes.json'));
  final shellFile = File(p.join(webRoot, 'index.html'));

  final Map<String, Object?> manifest = manifestFile.existsSync()
      ? (jsonDecode(manifestFile.readAsStringSync()) as Map)
          .cast<String, Object?>()
      : <String, Object?>{};
  final Map<String, Object?> routeMap =
      (manifest['routes'] as Map?)?.cast<String, Object?>() ??
          <String, Object?>{};

  final titles = <String, String>{
    for (final MapEntry<String, Object?> e in routeMap.entries)
      if ((e.value as Map?)?['title'] is String)
        e.key: (e.value as Map)['title'] as String,
  };
  final text = <String, List<String>>{
    for (final MapEntry<String, Object?> e in routeMap.entries)
      e.key: <String>[
        for (final Object? line
            in ((e.value as Map?)?['text'] as List?) ?? const <Object?>[])
          '$line',
      ],
  };
  // Each route's page, as `dartvel build web` renders it: the same function
  // renders it here, so a preview answers with the bytes a static build wrote.
  final pages = <String, DVRoutePage>{
    for (final MapEntry<String, Object?> e in routeMap.entries)
      if ((e.value as Map?)?['page'] is Map)
        e.key: DVRoutePage.fromJson(
            ((e.value as Map)['page'] as Map).cast<String, Object?>()),
  };
  // A mounted micro-site's routes, and where each one really answers. The
  // build has written these since federation landed and the deployed backend
  // has acted on them; this server read the same file and skipped the key,
  // so `dartvel dev --release` handed back the parent's own empty shell for a
  // module path and gave the developer nothing to go on.
  final locations = <String, String>{
    for (final MapEntry<String, Object?> e in routeMap.entries)
      if ((e.value as Map?)?['location'] is String)
        e.key: (e.value as Map)['location'] as String,
  };
  // Routes whose answer depends on who asks, so never sent before the data.
  final guarded = <String>{
    for (final MapEntry<String, Object?> e in routeMap.entries)
      if ((e.value as Map?)?['guarded'] == true) e.key,
  };
  // Where each guarded route's own guard sent the build's browser, which had
  // no session (dvProbeSignedOut).
  final signedOutAt = <String, String>{
    for (final MapEntry<String, Object?> e in routeMap.entries)
      if ((e.value as Map?)?['signedOut'] is String)
        e.key: (e.value as Map)['signedOut'] as String,
  };
  final siteUrl = manifest['siteUrl'] as String?;
  // dartvel.hosts, as the build carried it. Empty without hosts, and then
  // every request is served exactly as before.
  final DVHosts hosts = DVHosts.fromJson(manifest['hosts']);
  final DVSiteSeo site = DVSiteSeo.parse(manifest['site']);
  final DVWebServerSettings declared = DVWebServerSettings.parse(manifest['server']);
  final DVPageDataMode mode = pageDataMode ?? declared.pageDataMode;
  final Duration ttl = cacheTtl ?? declared.cacheTtl;
  final Duration stale = staleFor ?? declared.staleFor;
  final DVPageStreaming streamingMode = streaming == null
      ? declared.streamingMode
      : (streaming ? DVPageStreaming.head : DVPageStreaming.off);
  final bool stream = streamingMode != DVPageStreaming.off;
  // Each route's own deferred parts and first-frame images, from the build.
  // Read once: a preview serves one build, and a rebuild restarts it.
  final File preloadsFile = File(p.join(webRoot, dvRoutePreloadsFile));
  final DVRoutePreloads preloads = DVRoutePreloads.parse(
      preloadsFile.existsSync() ? preloadsFile.readAsStringSync() : null);
  // Given a store, the kept pages live there rather than in this process,
  // so a second server serves what the first resolved.
  final DVPageDataCache cache = DVPageDataCache(ttl: ttl, staleFor: stale, shared: pageStore);

  /// The data for [request], by the mode: resolved, kept, served stale, or
  /// not asked for at all.
  Future<DVPageData?> resolve(DVPageRequest? request) async {
    final DVPageDataResolver? resolver = pageData;
    if (resolver == null || request == null) return null;
    return cache.resolve(request, resolver, mode);
  }

  // dvServeRoute falls back to the site name and then to the path itself, so
  // without one a route nobody declared titles the tab with its own URL. The
  // shell already carries the site's title, written there by the same build.
  String? shellTitle;
  if (shellFile.existsSync()) {
    final match = RegExp(r'<title>(.*?)</title>', dotAll: true)
        .firstMatch(shellFile.readAsStringSync());
    shellTitle = match?.group(1)?.trim();
  }

  final files = createStaticHandler(webRoot);

  // The tenant the request named, current for everything this handler does.
  //
  // Nothing here resolved one, so a page whose data comes from a
  // tenant-scoped model rendered the default tenant's rows while the
  // deployed server rendered the caller's. That is the divergence this
  // target exists to avoid: the page a developer previews is meant to be
  // the page the server sends.
  //
  // Handed a map rather than the shelf request, because the resolver reads
  // the host and the headers and knows neither shape. requestedUri carries
  // the Host header, which is where a tenant subdomain lives; request.url
  // is the path alone.
  Future<Response> render(Request request) => dvWithRequestTenant(
        <String, Object?>{
          'url': request.requestedUri,
          'headers': request.headers,
        },
        // And the request's own Sec-GPC signal, in force for the page it
        // renders: a page is where the measurement an opt-out is about
        // usually starts.
        () => dvWithPrivacyOptOut(dvGlobalPrivacyControl(request.headers),
            () async {
          final path = '/${request.url.path}';

    // The admin, before anything else looks at the path.
    //
    // First because the answer for a hidden admin has to be the same nothing
    // the application returns for a route it does not serve. Falling through
    // to the static handler or the shell would answer a request for the
    // admin with the application's own page, which tells whoever asked that
    // the path means something here.
    if (publishedPages != null && path == core.dvPublishedPagesPath) {
      final core.Response? pages =
          await publishedPages.respond(await _coreRequest(request));
      if (pages != null) return _shelfResponse(pages);
    }
    // Without Studio nothing is published, and the web app still asks on
    // every page: an empty list, not a 404 in every visitor's console.
    if (publishedPages == null &&
        path == core.dvPublishedPagesPath &&
        request.method == 'GET') {
      return Response.ok('{"pages":[]}', headers: <String, String>{
        'content-type': 'application/json; charset=utf-8',
        'cache-control': 'no-store',
      });
    }

    // Interface text changed in Studio, one JSON per language for the app.
    if (adminServer != null) {
      final core.Response? text = await adminServer.api.interfaceText
          .respond(await _coreRequest(request));
      if (text != null) return _shelfResponse(text);
    }

    if (modelData != null &&
        (path == core.dvModelDataPath ||
            path.startsWith('${core.dvModelDataPath}/'))) {
      final core.Response? data =
          await modelData.respond(await _coreRequest(request));
      if (data != null) return _shelfResponse(data);
    }

    if (adminServer != null) {
      if (adminServer.mount.owns(path)) {
        final core.Response? answered =
            await adminServer.respond(await _coreRequest(request));
        if (answered == null) {
          return Response(dvAdminHiddenStatus,
              body: '', headers: dvAdminHiddenHeaders);
        }
        return _shelfResponse(answered);
      }
      // Studio's code, loaded from the site root like any deferred part, and
      // never a file here: given to a caller the grant admits, and to anybody
      // else answered as the path that does not exist that it is for them.
      if (path.length > 1 &&
          adminServer.studioParts.containsKey(path.substring(1))) {
        final core.Response? part =
            await adminServer.respond(await _coreRequest(request));
        if (part != null) return _shelfResponse(part);
      }
    } else if (admin != null &&
        dvAdminFor(path, admin, authenticated: false) !=
            DVAdminRequest.notTheAdmin) {
      // A mount with nothing to answer it: hidden, whoever asks.
      return Response(dvAdminHiddenStatus,
          body: '', headers: dvAdminHiddenHeaders);
    }

    // With dartvel.hosts, robots.txt and the sitemap answer per host, ahead
    // of the files the build wrote, as on the deployed server.
    if (hosts.isNotEmpty) {
      String? built(String name) {
        final File file = File(p.join(webRoot, name));
        return file.existsSync() ? file.readAsStringSync() : null;
      }

      final DVHostSiteFile? hostFile = dvHostSiteFileFor(
        hosts,
        host: _shelfRequestHost(request),
        path: path,
        patterns: routeMap.keys,
        robots: built('robots.txt'),
        sitemap: built('sitemap.xml'),
      );
      if (hostFile != null) {
        return Response(hostFile.status, body: hostFile.body, headers: <String, String>{
          'content-type': hostFile.contentType,
          'cache-control': hostFile.status == 200 ? 'public, no-cache' : 'no-store',
        });
      }
    }

    // A file on disk wins, so main.dart.js and the assets are served as
    // themselves. index.html does not: it is the shell, and serving it raw
    // would hand back a page with no route metadata at all.
    final onDisk = File(p.join(webRoot, request.url.path));
    if (request.url.path.isNotEmpty && onDisk.existsSync()) {
      return files(request);
    }

    // dartvel.redirects with the ones saved in Studio laid over them.
    final Object? redirects = await core.DVStoredRedirects.current.over(manifest['redirects']);

    // dartvel.hosts redirecting hosts, as the deployed server answers them.
    final core.DVHostRedirectAnswer? hostMoved = core.dvHostRedirectAnswer(
      core.DVHostRedirect.listFromJson(manifest['hostRedirects']),
      host: _shelfRequestHost(request),
      rawPath: '/${request.url.path}',
      query: request.url.query,
      siteRedirects: redirects,
    );
    if (hostMoved != null) {
      return Response(hostMoved.status, headers: <String, String>{'location': hostMoved.location});
    }

    // dartvel.redirects, as the deployed server answers them (dartvel_shelf).
    final core.DVConfiguredRedirect? configured =
        core.dvConfiguredRedirect(redirects, '/${request.url.path}');
    if (configured != null && configured.stored) core.DVStoredRedirects.current.countHit('/${request.url.path}');
    final bool gone = configured?.gone ?? false;
    if (configured != null && !gone) {
      return Response(configured.status,
          headers: <String, String>{'location': core.dvRedirectLocation(configured.to, request.url.query)});
    }

    if (!shellFile.existsSync()) {
      return Response.notFound('No index.html in $webRoot.');
    }

    // dartvel.hosts: the route this host's path means, a 301 when another
    // host owns it, and the page rendered at its own path on its owner's
    // origin -- dvHostedRequest, which the deployed server calls too.
    bool isRoute(String route) => dvMatchRoute(route, routeMap.keys) != null;
    final DVHostedRequest? hosted = hosts.isEmpty
        ? null
        : dvHostedRequest(
            hosts,
            host: _shelfRequestHost(request),
            rawPath: path,
            query: request.url.query,
            isRoute: isRoute,
          );
    final String? hostedRedirect = hosted?.redirect;
    if (hostedRedirect != null) {
      return Response(301, headers: <String, String>{'location': hostedRedirect});
    }
    final String cleanPath = hosted?.path ?? (path == '/' ? '/' : path.replaceAll(RegExp(r'/+$'), ''));
    final String pagePath = hosted?.pagePath ?? cleanPath;
    final String? pageSiteUrl = hosted?.siteUrl ?? siteUrl;

    // Federated first, ahead of resolving anything: the page belongs to the
    // module and the parent has no data for it, so asking a resolver would
    // be work thrown away at best and a wrong answer at worst.
    if (locations.isNotEmpty) {
      final DVPageRequest? mounted = dvMatchRoute(cleanPath, locations.keys);
      if (mounted != null) {
        final String target =
            dvFederatedTarget(locations[mounted.pattern]!, mounted);
        if (target.isNotEmpty) {
          return Response.found(target);
        }
        // A location that is not somewhere to send anybody falls through to
        // the ordinary page rather than redirecting: dvFederatedTarget
        // refuses anything that is not http or https with a host, and
        // obeying it anyway is how an open redirect starts.
      }
    }

    const Map<String, String> htmlHeaders = <String, String>{
      'content-type': 'text/html; charset=utf-8',
      // Assembled per request, so a cached copy is the thing this target
      // exists to avoid.
      'cache-control': 'no-store',
    };

    final String shell = shellFile.readAsStringSync();
    // What the head falls back to when the page says nothing itself: what
    // this server was constructed with, then what dartvel.seo declared and
    // the build carried in the manifest, then the shell's own title. Not
    // optional decoration -- rendering replaces the shell's head block
    // wholesale, so a value missing here is a value deleted from the page.
    // A host's own name and description stand in for dartvel.seo's there.
    final String? siteDescription =
        description ?? hosted?.description ?? site.description;
    final String? siteImage = image ?? site.image;
    final String? name =
        siteName ?? hosted?.siteName ?? site.name ?? shellTitle;

    final DVPageRequest? matched =
        gone ? null : dvMatchRoute(cleanPath, routeMap.keys, headers: request.headers, query: request.url.queryParameters);
    // The route's own parts and images: they depend on the route, never on
    // the data, so they go in whatever part of the head goes first.
    final String routePreloads = matched == null
        ? ''
        : preloads.linksFor(matched.pattern, shell: shell);

    // `shell`: the head goes out before the data exists, except for a
    // guarded route, whose status depends on the data.
    if (streamingMode == DVPageStreaming.shell &&
        pageData != null &&
        matched != null &&
        !guarded.contains(matched.pattern)) {
      final Stream<String>? chunks = dvShellFirstChunks(
        shell: shell,
        path: pagePath,
        // dvServeRoute's rule, so the title is the one this server writes
        // without streaming.
        title: titles[matched.pattern] ?? name ?? cleanPath,
        text: text[matched.pattern] ?? const <String>[],
        refusedTitle: name ?? cleanPath,
        resolving: resolve(matched),
        siteUrl: pageSiteUrl,
        siteName: name,
        description: siteDescription,
        image: siteImage,
        preloads: routePreloads,
        routePage: pages[matched.pattern]?.at(pagePath, siteUrl: hosted?.siteUrl),
      );
      if (chunks != null) {
        return Response.ok(
            (hosted == null
                    ? chunks
                    : chunks.map((String chunk) =>
                        hosted.withLinks(chunk, isRoute: isRoute)))
                .map<List<int>>(utf8.encode),
            headers: htmlHeaders);
      }
    }

    DVPageData? data = await resolve(matched);
    // As the deployed server answers (dartvel_shelf's SSR): a page's data
    // may send the browser on, and a path no route serves asks the
    // not-found route's data function whether it goes somewhere.
    if (!gone && pageData != null && matched == null && routeMap.containsKey('/404')) {
      final DVPageData? notFound = await pageData(DVPageRequest(
        path: cleanPath,
        pattern: '/404',
        params: const <String, String>{},
        headers: request.headers,
        query: request.url.queryParameters,
      ));
      if (notFound?.redirect != null) data = notFound;
    }
    final core.DVPageRedirect? sendOn = data?.redirect;
    if (sendOn != null) {
      final Uri to = Uri.parse(sendOn.to);
      return Response(sendOn.status.code, headers: <String, String>{
        'location': hosted == null ? sendOn.to : hosted.publicUrl(to.path, query: to.query),
        'cache-control': sendOn.status.isPermanent ? 'public, max-age=3600' : 'no-store',
      });
    }

    // A guarded route for somebody signed out goes where the application's
    // own guard sent the build's browser, as the deployed server sends it
    // (dartvel_shelf's SSR); or, when the guard let the browser stay, gets
    // the screen the build captured there. Otherwise the declared sign-in
    // page; never the guarded screen itself.
    final String? landed = matched == null ? null : signedOutAt[matched.pattern];
    final String? guardSent = matched == null || landed == null || !guarded.contains(matched.pattern)
        ? null
        : core.dvGuardSignedOutLocation(hosted, landed, matched);
    final bool keptInPlace = guardSent != null &&
        Uri.parse(landed!).path == core.dvGuardProbePath(matched!.pattern);
    final bool signedOut = matched != null &&
        guarded.contains(matched.pattern) &&
        (data == null || data.visibility == DVPageVisibility.public) &&
        !await _signedIn(request);
    if (signedOut && guardSent != null && !keptInPlace) {
      return Response.found(guardSent,
          headers: const <String, String>{'cache-control': 'no-store'});
    }
    if (signedOut && guardSent == null) {
      final Object? signIn = manifest['signIn'];
      if (signIn is String && signIn.isNotEmpty && signIn != cleanPath) {
        final String from =
            '$cleanPath${request.url.hasQuery ? '?${request.url.query}' : ''}';
        return Response.found(core.dvHostedSignInLocation(hosted, signIn, from),
            headers: const <String, String>{'cache-control': 'no-store'});
      }
      return Response(401,
          body: dvServeRoute(
            shell: shell,
            path: pagePath,
            routes: const <String, String>{},
            text: const <String, List<String>>{},
            siteUrl: pageSiteUrl,
            siteName: name,
          ),
          headers: htmlHeaders);
    }

    // Hidden or unauthorized: the shell with none of the data, and the
    // status that says why, so a crawler indexes nothing and the client can
    // sign the person in. The site's description and image stay off too --
    // they describe a page the reader is not being shown.
    if (data != null && data.visibility != DVPageVisibility.public) {
      final String bare = dvServeRoute(
        shell: shell,
        path: pagePath,
        routes: const <String, String>{},
        text: const <String, List<String>>{},
        siteUrl: pageSiteUrl,
        siteName: name,
      );
      return Response(data.visibility == DVPageVisibility.hidden ? 404 : 401, body: bare, headers: htmlHeaders);
    }

    // A guard that keeps signed-out visitors in place: its captured page is
    // their screen, and a signed-in reader is not sent it.
    final DVRoutePage? routePage =
        matched == null || (keptInPlace && !signedOut) ? null : pages[matched.pattern];
    final String page = data == null && routePage != null
        ? dvRenderRoutePage(shell, routePage.at(pagePath, siteUrl: hosted?.siteUrl))
        : data == null
        ? dvServeRoute(
            shell: shell,
            path: pagePath,
            routes: titles,
            text: text,
            route: cleanPath,
            siteUrl: pageSiteUrl,
            description: siteDescription,
            image: siteImage,
            siteName: name,
          )
        : dvRenderPage(
            shell: shell,
            path: pagePath,
            data: data,
            siteUrl: pageSiteUrl,
            siteName: name,
            description: siteDescription,
            image: siteImage,
            route: routePage?.at(pagePath, siteUrl: hosted?.siteUrl),
          );

    // The route's own parts and images at the end of its head, as the
    // deployed server writes them, and its links as that server writes
    // them for the host asked.
    // Interface text changed in Studio, as the deployed server applies it.
    final String linked = hosted?.withLinks(page, isRoute: isRoute) ?? page;
    final String served = dvMinifyHtml(dvWithPreloads(
        await core.DVInterfaceText.served?.translatePage(linked) ?? linked,
        routePreloads));

    // A path nothing serves is a 404, with the shell still the body so the
    // app draws its not-found page. Answering 200 was a soft 404: a crawler
    // indexed every mistyped address as a page. A Studio page is a route the
    // manifest does not list, so the published ones are asked first, and a
    // manifest with no routes at all says nothing about what is missing.
    if (gone) return Response(410, body: served, headers: htmlHeaders);
    if (matched == null &&
        routeMap.isNotEmpty &&
        !(await publishedPages?.routes() ?? const <String>{})
            .contains(cleanPath)) {
      return Response.notFound(served, headers: htmlHeaders);
    }

    // A sign-in screen at a private address: nothing for a search engine.
    final Map<String, String> pageHeaders = keptInPlace && signedOut
        ? <String, String>{...htmlHeaders, 'x-robots-tag': 'noindex, nofollow'}
        : htmlHeaders;
    if (!stream) return Response.ok(served, headers: pageHeaders);

    // Streamed: the head goes out as its own chunk, the rest after it, so
    // the title is on the wire before the body is. Where the cut goes is
    // dvPageChunks' decision rather than this file's, because the backend
    // streams too and two copies of the rule drift.
    // No content-length, so the server sends it chunked; shelf treats an
    // explicit chunked header as a body already encoded, which this is not.
    return Response.ok(
      Stream<List<int>>.fromIterable(
        <List<int>>[for (final String c in dvPageChunks(served)) utf8.encode(c)],
      ),
      headers: pageHeaders,
    );
        }),
      );
  final documents = DVRenderedPageCache();
  Future<Response> answer(Request request) async {
    // With dartvel.hosts, the route the host maps the path to, and the
    // document kept per effective host.
    final String? effectiveHost =
        hosts.isEmpty ? null : _shelfRequestHost(request);
    final path = hosts.isEmpty
        ? '/${request.url.path}'.replaceAll(RegExp(r'/+$'), '')
        : dvHostedRequest(hosts,
                host: effectiveHost,
                rawPath: '/${request.url.path}',
                isRoute: (_) => false)
            .path;
    final matched = dvMatchRoute(path.isEmpty ? '/' : path, routeMap.keys);
    final route = matched == null ? null : routeMap[matched.pattern];
    if ((request.url.path.isNotEmpty &&
            File(p.join(webRoot, request.url.path)).existsSync()) ||
        (admin?.owns('/${request.url.path}') ?? false) ||
        (adminServer?.mount.owns('/${request.url.path}') ?? false) ||
        !dvMayCacheRenderedPage(
          request.method,
          request.headers,
          route is Map ? route : null,
          staticContent: dvPageResolverIsStatic(pageData, matched?.pattern),
        )) {
      return render(request);
    }
    final key = dvRenderedPageKey(
      hosts.isEmpty
          ? webRoot
          : '$webRoot|host=${hosts.matchOrPrimary(effectiveHost).origin}',
      request.requestedUri,
      request.headers,
      // As the deployed server: a kept page's render reads no query.
      pageReadsQuery: false,
    );
    DVRenderedPage? kept = documents.get(key);
    if (kept == null) {
      final generation = dvRenderedPagesGeneration;
      final response = await render(request);
      if (response.statusCode != 200 ||
          response.headers.containsKey('set-cookie') ||
          (response.headers['content-type'] ?? '')
                  .split(';')
                  .first
                  .trim()
                  .toLowerCase() !=
              'text/html') {
        return response;
      }
      final bytes = await response.read().expand((chunk) => chunk).toList();
      final headers = {...response.headers, ...dvRenderedPageHeaders(bytes)};
      documents.put(
        key,
        bytes,
        headers,
        status: response.statusCode,
        generation: generation,
      );
      kept = DVRenderedPage(bytes, headers);
    }
    final notModified = dvRenderedPageNotModified(
      request.headers['if-none-match'],
      kept.headers['etag']!,
    );
    return Response(
      notModified ? 304 : 200,
      headers: kept.headers,
      body: notModified ? null : kept.bytes,
    );
  }

  // The headers the deployed server's serve() adds to every response, added
  // here as well so the preview answers with what production sends.
  return (Request request) async {
    final Response response = await answer(request);
    final Map<String, String> missing = <String, String>{
      for (final MapEntry<String, String> header in securityHeaders.entries)
        if (!response.headers.containsKey(header.key)) header.key: header.value,
    };
    return missing.isEmpty ? response : response.change(headers: missing);
  };
}


/// [request] as the runtime's own request, for a server written against it.
Future<core.Request> _coreRequest(Request request) async => core.Request(
      method: request.method,
      url: request.requestedUri,
      headers: core.Headers(<String, dynamic>{
        for (final MapEntry<String, List<String>> header
            in request.headersAll.entries)
          header.key: header.value,
      }),
      bodyStream: request.read(),
    );

/// The runtime's [response] as shelf's.
Response _shelfResponse(core.Response response) => Response(
      response.status,
      body: response.body?.bytes().asStream(),
      headers: <String, Object>{
        for (final MapEntry<String, List<String>> header
            in response.headers.multiValueMap.entries)
          header.key: header.value,
      },
    );

/// Whether [request] carries a live session of the application's own.
Future<bool> _signedIn(Request request) async {
  final core.DVSessionAuthenticationResult result =
      // The same question every server asks, on the request as the deployed
      // server sees it.
      await core.DVSessionAuthentication.ofRequest(core.Request(
        method: request.method,
        url: request.requestedUri,
        headers: core.Headers(<String, dynamic>{
          for (final MapEntry<String, List<String>> header in request.headersAll.entries)
            header.key: header.value,
        }),
        // Headers only: shelf's body can be read once, and the handler
        // that answers the request may still need it.
        bodyStream: const Stream<List<int>>.empty(),
      ));
  return !result.refused && result.principal != null;
}

/// One entry of `dartvel.redirects`.
final class DVConfiguredRedirectDeclaration {
  const DVConfiguredRedirectDeclaration(this.to, {this.status = 301});

  final String to;
  final int status;
}

/// `dartvel.redirects` from pubspec: `from: to`, or `from: {to: ..., status: 302}`.
///
/// A source is a path on this site; a target is a path or an http(s) URL; the
/// status one of 301, 302, 307 or 308. Anything else is reported in [problems]
/// and left out, never guessed at.
Map<String, DVConfiguredRedirectDeclaration> dvParseRedirects(Object? section, List<String> problems) {
  final Map<String, DVConfiguredRedirectDeclaration> out = <String, DVConfiguredRedirectDeclaration>{};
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
    out[from] = DVConfiguredRedirectDeclaration(to, status: status);
  }
  return out;
}

/// `dartvel.hosts` from the `dartvel:` section of pubspec.yaml, the primary
/// host's siteUrl defaulting to `dartvel.seo.siteUrl`. Every problem is
/// reported; a build with any refuses to continue.
DVHostsParse dvHostsConfig(Map<Object?, Object?> dartvel) {
  final Object? seo = dartvel['seo'];
  final Object? siteUrl = seo is Map ? seo['siteUrl'] : null;
  return DVHosts.parse(dartvel['hosts'],
      defaultSiteUrl: siteUrl is String ? siteUrl : null);
}

/// What `dartvel build web` says when `dartvel.hosts` is declared, or null.
/// A static host serves one set of files on every hostname, so the mounts,
/// redirects and per-host sitemaps are the web-server build's to do.
String? dvStaticHostsWarning(Map<Object?, Object?> dartvel) =>
    dartvel['hosts'] == null
        ? null
        : 'dartvel.hosts is served only by `dartvel build web-server`. This '
            'static build serves every page on every host, with canonical '
            'URLs and a sitemap on dartvel.seo.siteUrl.';

/// The description a page's head falls back to on the host that owns
/// [route]: a page's own [declared] description always, then that host's
/// `description`, then the site-wide [site] one.
String? dvHostPageDescription(DVHosts hosts, String route,
        {String? declared, String? site}) =>
    declared ?? hosts.ownerOfPattern(route)?.description ?? site;

/// The site name on the host that owns [route]: that host's `name`, or the
/// site-wide [siteName].
String dvHostPageSiteName(DVHosts hosts, String route, String siteName) =>
    hosts.ownerOfPattern(route)?.name ?? siteName;

/// The host a shelf request was made for: `X-Forwarded-Host` when the
/// connection's peer is a proxy `dartvel.server.trustedProxies` trusts,
/// `Host` otherwise -- the trust decided by the client-address resolver, as
/// on the deployed server.
String? _shelfRequestHost(Request request) {
  final Object? info = request.context['shelf.io.connection_info'];
  final String? peer =
      info is HttpConnectionInfo ? info.remoteAddress.address : null;
  return dvEffectiveHost(
    host: request.headers['host'],
    forwardedHost: request.headers['x-forwarded-host'],
    peerIsTrustedProxy: DVClientAddress.current.peerIsTrusted(
        <String, Object?>{'peerAddress': peer}),
  );
}

/// The sign-in page for a signed-out request, at its public URL when the
/// site has hosts: it may be on another host from the one asked.
