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

import 'package:dartvel_core/dartvel.dart' show DVRoutePage, DVCacheAdapter, DVImageVariants, DVPageDataCache, DVPageDataMode, DVPageDataResolver, DVPageRequest, DVPageStreaming, DVSiteSeo, DVSitemapSource, DVWebServerSettings, dvGlobalPrivacyControl, dvMatchRoute, dvRenderRoute, dvWithPrivacyOptOut, dvWithRequestTenant;
// dartvel.hosts, as the build reads it from pubspec.yaml.
import 'package:dartvel_core/dartvel.dart' show DVHosts, DVHostsParse;
// dartvel.redirects: one type and one parser, core's.
import 'package:dartvel_core/dartvel.dart' show DVConfiguredRedirect;
import 'package:dartvel_core/dartvel.dart' as core
    show
        DVAdminServer,
        DVInterfaceText,
        DVModelDataApi,
        DVPublishedPages,
        dvDefaultSecurityHeaders,
        Headers,
        Request,
        Response,
        dvPublishedPagesPath;
import 'package:dartvel_core/http.dart' as core show Body, DVPeerAddress, Headers, Response;
// The page pipeline and the site's front, the deployed server's own.
import 'package:dartvel_shelf/dartvel_shelf.dart' show DVPagePolicy, dvPagePolicy, dvServePage, dvSiteFrontResponse;
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:shelf_static/shelf_static.dart';

import 'admin_mount.dart';
import 'admin_serving.dart';

export 'package:dartvel_core/dartvel.dart' show DVConfiguredRedirect, dvParseRedirects;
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
  Map<String, Object?> captureAnswers = const <String, Object?>{},
  Map<String, Object?> captureSession = const <String, Object?>{},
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
      // The capture answers the server reads again as each visitor, to say
      // their own values in the captured page (capture/answers.json).
      if (captureAnswers.isNotEmpty) 'captureAnswers': captureAnswers,
      // The session the build signed its guarded captures in with: read again
      // as each signed-in visitor, and only for a guarded route, so a public
      // page is never aligned with who is asking (guarded_capture.dart).
      if (captureSession.isNotEmpty) 'captureSession': captureSession,
      // dartvel.redirects, answered by the server before anything else.
      if (redirects.isNotEmpty)
        'redirects': <String, Object?>{
          for (final MapEntry<String, DVConfiguredRedirectDeclaration> r in redirects.entries)
            r.key: r.value.toJson(),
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
            // None for a guarded route: its source literals (`canCreate`, `]}`)
            // were served to signed-in readers as the page (guarded_capture.dart).
            'text': guarded.contains(route) ? const <String>[] : text[route] ?? const <String>[],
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

/// The server `dartvel build web-server` is for, as `dartvel dev --release`
/// runs it.
///
/// The static target prerenders a file per route. This one keeps one shell and
/// assembles the page when it is asked for, so a route's title, canonical and
/// crawler-visible text are computed per request rather than baked in.
///
/// The page itself is dartvel_shelf's [dvServePage], the same function the
/// deployed binary falls back to, and what the site answers ahead of its
/// files is the binary's [dvSiteFrontResponse]. This handler was a second
/// copy of that pipeline, and the copies drifted: the preview served a bare
/// shell where the binary served the application's not-found page, ignored
/// the off switches and switched-off modules, and the binary ignored the
/// reader's Global Privacy Control signal on pages. What is left here is
/// only what the binary answers with its router: Studio, the pages it
/// published, the data API, and the site's files from disk.
///
/// Anything that is not a file on disk is a route, including paths no route
/// matches: the application owns its not-found page, and the server's own
/// would replace it with a blank one.
///
/// [streaming] overrides what the build declared: true is the head written
/// ahead of the body, false one write. Left null, the declaration decides,
/// `shell` included. [pageDataMode], [cacheTtl] and [staleFor] stand in for
/// the declaration the same way, and [description], [image] and [siteName]
/// for what dartvel.seo declared.
Handler dvWebServerHandler({
  required String webRoot,
  String? description,
  String? image,
  String? siteName,
  DVPageDataResolver? pageData,
  // The pages written since the build (a blog's posts), added to
  // /sitemap.xml as the deployed server adds them (dv.serve(sitemapEntries:)).
  Iterable<DVSitemapSource> sitemapEntries = const <DVSitemapSource>[],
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
  // The model data API, at /_dartvel/data and, when dartvel.dataApi turns
  // outside access on, at its alias.
  core.DVModelDataApi? modelData,
  // What every response carries unless it set its own: the binary's set, so
  // the preview answers as production does (cross-origin isolation included).
  Map<String, String> securityHeaders = core.dvDefaultSecurityHeaders,
  // dartvel.security.pageCsp, as the binary is built with it: every HTML
  // response gets it, its 'inline-scripts' source filled in per page by the
  // same step the binary's serve() runs. Null sends none.
  String? pageContentSecurityPolicy,
}) {
  // The pages this serves carry the interface text changed in Studio,
  // applied by the page pipeline as the deployed server applies it.
  core.DVInterfaceText.served = adminServer?.api.interfaceText;
  final File manifestFile = File(p.join(webRoot, 'dartvel_routes.json'));
  final Object? manifest = manifestFile.existsSync() ? jsonDecode(manifestFile.readAsStringSync()) : null;
  final DVWebServerSettings declared =
      DVWebServerSettings.parse(manifest is Map ? manifest['server'] : null);
  // What this server was started with in place of the declaration; null when
  // nothing was, and the build's declaration decides on every request.
  final DVWebServerSettings? settings =
      pageDataMode == null && cacheTtl == null && staleFor == null && streaming == null
          ? null
          : DVWebServerSettings(
              pageDataMode: pageDataMode ?? declared.pageDataMode,
              cacheTtl: cacheTtl ?? declared.cacheTtl,
              staleFor: staleFor ?? declared.staleFor,
              streamingMode: streaming == null
                  ? declared.streamingMode
                  : (streaming ? DVPageStreaming.head : DVPageStreaming.off),
              cache: declared.cache,
              http: declared.http,
            );
  final DVSiteSeo? site = description == null && image == null && siteName == null
      ? null
      : DVSiteSeo(name: siteName, description: description, image: image);
  // The kept page data, this server's own: given a store, it lives there
  // rather than in this process, so a second server serves what the first
  // resolved.
  final DVWebServerSettings effective = settings ?? declared;
  final DVPageDataCache cache =
      DVPageDataCache(ttl: effective.cacheTtl, staleFor: effective.staleFor, shared: pageStore);

  final Handler files = createStaticHandler(webRoot);

  Future<Response> answer(Request request) {
    // Headers only: shelf's body can be read once, and Studio's handlers
    // below read it from the request themselves.
    final core.Request page = core.Request(
      method: request.method,
      url: request.requestedUri,
      headers: _coreHeaders(request),
      bodyStream: const Stream<List<int>>.empty(),
      peerAddressOf: _peer(request),
    );
    // The tenant the request named and its Global Privacy Control signal, in
    // force for Studio and the data API as for the page.
    return dvWithRequestTenant(
        page,
        () => dvWithPrivacyOptOut(dvGlobalPrivacyControl(request.headers), () async {
              final String path = '/${request.url.path}';
              // The request with its body, made once: shelf's body can be read
              // once, and more than one of Studio's handlers may be asked.
              core.Request? full;
              core.Request withBody() => full ??= _coreRequest(request);

              // The admin, before anything else looks at the path.
              //
              // First because the answer for a hidden admin has to be the same
              // nothing the application returns for a route it does not serve.
              // Falling through to the static handler or the shell would answer
              // a request for the admin with the application's own page, which
              // tells whoever asked that the path means something here.
              if (publishedPages != null && path == core.dvPublishedPagesPath) {
                final core.Response? pages = await publishedPages.respond(withBody());
                if (pages != null) return await _shelfResponse(pages);
              }
              // Without Studio nothing is published, and the web app still asks
              // on every page: an empty list, not a 404 in every visitor's
              // console.
              if (publishedPages == null && path == core.dvPublishedPagesPath && request.method == 'GET') {
                return Response.ok('{"pages":[]}', headers: <String, String>{
                  'content-type': 'application/json; charset=utf-8',
                  'cache-control': 'no-store',
                });
              }

              // Interface text changed in Studio, one JSON per language for the app.
              if (adminServer != null) {
                final core.Response? text = await adminServer.api.interfaceText.respond(withBody());
                if (text != null) return await _shelfResponse(text);
              }

              if (modelData != null && modelData.owns(path)) {
                final core.Response? data = await modelData.respond(withBody());
                if (data != null) return await _shelfResponse(data);
              }

              if (adminServer != null) {
                if (adminServer.mount.owns(path)) {
                  final core.Response? answered = await adminServer.respond(withBody());
                  if (answered == null) {
                    return Response(dvAdminHiddenStatus, body: '', headers: dvAdminHiddenHeaders);
                  }
                  return await _shelfResponse(answered);
                }
                // Studio's code, loaded from the site root like any deferred
                // part, and never a file here: given to a caller the grant
                // admits, and to anybody else answered as the path that does
                // not exist that it is for them.
                if (path.length > 1 && adminServer.studioParts.containsKey(path.substring(1))) {
                  final core.Response? part = await adminServer.respond(withBody());
                  if (part != null) return await _shelfResponse(part);
                }
              } else if (admin != null &&
                  dvAdminFor(path, admin, authenticated: false) != DVAdminRequest.notTheAdmin) {
                // A mount with nothing to answer it: hidden, whoever asks.
                return Response(dvAdminHiddenStatus, body: '', headers: dvAdminHiddenHeaders);
              }

              // A resized image, robots.txt and the sitemap for the host or
              // tenant asked, and an HTML file with the off switches applied:
              // what the deployed server answers ahead of its files.
              final core.Response? front = await dvSiteFrontResponse(page, webRoot, sitemapEntries: sitemapEntries);
              if (front != null) return await _shelfResponse(front);

              // A file on disk wins, so main.dart.js and the assets are served
              // as themselves.
              if (request.url.path.isNotEmpty && File(p.join(webRoot, request.url.path)).existsSync()) {
                return files(request);
              }

              // Every other path is a page, answered by the deployed server's
              // own pipeline. A Studio page is a route the manifest does not
              // list, so the published ones are asked before a path is called
              // missing.
              return await _shelfResponse(await dvServePage(
                page,
                webRoot,
                pageData: pageData,
                cache: cache,
                pageStore: pageStore,
                publishedRoutes: publishedPages?.routes,
                serverSettings: settings,
                siteSeo: site,
              ));
            }));
  }

  // The headers the deployed server's serve() adds to every response, added
  // here as well so the preview answers with what production sends.
  // And the page Content-Security-Policy, after them as there.
  final DVPagePolicy? pagePolicy = dvPagePolicy(pageContentSecurityPolicy, webRoot);
  return (Request request) async {
    final Response response = await answer(request);
    final Map<String, String> missing = <String, String>{
      for (final MapEntry<String, String> header in securityHeaders.entries)
        if (!response.headers.containsKey(header.key)) header.key: header.value,
    };
    final Response secured = missing.isEmpty ? response : response.change(headers: missing);
    // Only HTML goes through the step (it decides the same), so a script or
    // an image is sent as the static handler streams it, not read into
    // memory to be looked at.
    if (pagePolicy == null || !(secured.mimeType ?? '').startsWith('text/html')) return secured;
    return _shelfResponse(await pagePolicy(_runtimeResponse(secured)));
  };
}

/// Shelf's [response] as the runtime's, for a step written against it. A
/// body of unknown length is a stream, as the page pipeline streams one.
core.Response _runtimeResponse(Response response) => core.Response(
      response.statusCode,
      headers: core.Headers(<String, dynamic>{
        for (final MapEntry<String, List<String>> header in response.headersAll.entries) header.key: header.value,
      }),
      body: response.read(),
      isStream: response.contentLength == null,
    );

/// [request]'s headers as the runtime's, every value kept.
core.Headers _coreHeaders(Request request) => core.Headers(<String, dynamic>{
      for (final MapEntry<String, List<String>> header in request.headersAll.entries)
        header.key: header.value,
    });

/// The connection's peer, as the runtime's client-address resolver reads it,
/// so a trusted proxy's X-Forwarded-Host decides the host here as on the
/// deployed server.
core.DVPeerAddress? Function() _peer(Request request) => () {
      final Object? info = request.context['shelf.io.connection_info'];
      return info is HttpConnectionInfo ? core.DVPeerAddress.tryParse(info.remoteAddress.address) : null;
    };

/// [request] as the runtime's own request, for a server written against it.
core.Request _coreRequest(Request request) => core.Request(
      method: request.method,
      url: request.requestedUri,
      headers: _coreHeaders(request),
      bodyStream: request.read(),
      peerAddressOf: _peer(request),
    );

/// The runtime's [response] as shelf's. A streamed page stays a stream, so
/// its head is on the wire before its data is; anything else goes out whole,
/// with its length.
Future<Response> _shelfResponse(core.Response response) async {
  final core.Body? body = response.body;
  return Response(
    response.status,
    body: body == null ? null : (response.isStream ? body.stream : await body.bytes()),
    headers: <String, Object>{
      for (final MapEntry<String, List<String>> header in response.headers.multiValueMap.entries)
        header.key: header.value,
    },
  );
}

/// One entry of `dartvel.redirects`: core's [DVConfiguredRedirect], the type
/// the manifest is written from and the server reads, under the name the
/// build has always used for it. [dvParseRedirects] is core's too.
typedef DVConfiguredRedirectDeclaration = DVConfiguredRedirect;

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

