library dartvel_shelf;

export 'package:dartvel_core/http.dart';
export 'src/server_ffi_required.dart' if (dart.library.ffi) 'src/server.dart'
    show serve, ServerHandle, TlsConfig, CorsOptions, embedNativeServerLibrary, embedNativeServerLibraryAt;
// The one request-to-page pipeline and what a site answers ahead of its
// files, for every server that serves a web-server build's pages.
export 'src/ssr_helper.dart' show dvServePage, dvSiteFrontResponse;
export 'src/capture_answers_serving.dart' show dvServingApp;
// The page Content-Security-Policy step, the same for serve() and the preview.
export 'src/page_policy.dart' show DVPagePolicy, dvPagePolicy;
