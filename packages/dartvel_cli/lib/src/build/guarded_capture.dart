/// Guarded routes, captured signed in.
///
/// The capture used to skip every guarded route: the capturing browser had no
/// session, so it would have read the sign-in page. A signed-in reader was
/// then served the route's title over string literals scraped from its
/// source (`canCreate`, `]}`, `studioUrl`), with no links and no layout
/// (Dartvel Cloud's 25 signed-in pages, 31 Dec 2026).
///
/// Now a web-server build opens each guarded route a second time, signed in
/// as a stand-in: the project's own `GET /auth/session` capture answer (its
/// fixture user, in `capture/answers.json`), or [dvStandInSession]. The
/// page is captured as the app draws it for somebody signed in -- its
/// navigation, links, text and theme. Every word the stand-in's session and
/// the project's answers say is marked as sample data and is never served as
/// it is: the server reads the session and the answers again as each visitor
/// and says that visitor's values in their place (dvAlignCaptureData), or
/// leaves them out.
///
/// A capture is kept only when the page stayed on its route (a guard that
/// refuses the stand-in -- a role, a policy -- sent it somewhere else, and
/// that page is not this route's) and every backend call it made was
/// answered (one drawn without its data says "loading" or "could not be
/// loaded" to a reader whose data is there). A route not kept is served as
/// the app shell ([dvGuardedRoutePage]): never source text.
library;

import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show DVRoutePage, dvGuardedShellDocument;
import 'package:path/path.dart' as p;

import 'capture_answers.dart';

/// The session the capture signs in with when the project names none: what
/// `GET /auth/session` answers a signed-in browser, for a person who does
/// not exist.
const Map<String, Object?> dvStandInSession = <String, Object?>{
  'session': <String, Object?>{
    'id': 'dv-capture-session',
    'userId': 'dv-capture-user',
    'createdAt': '2026-01-01T00:00:00.000Z',
    'lastSeenAt': '2026-01-01T00:00:00.000Z',
  },
  'user': <String, Object?>{
    'id': 'dv-capture-user',
    'email': 'sample.person@example.com',
    'name': 'Sample Person',
  },
};

/// The project's capture answers with nobody signed in, for the public pass;
/// null when it has none.
DVCaptureAnswers? dvPublicCaptureAnswers(String projectRoot) =>
    DVCaptureAnswers.load(projectRoot)?.withoutSession();

/// The project's capture answers signed in, for the guarded pass and for
/// what the build marks as sample data: its own session answer, or
/// [dvStandInSession].
DVCaptureAnswers dvSignedInCaptureAnswers(String projectRoot) =>
    (DVCaptureAnswers.load(projectRoot) ?? DVCaptureAnswers(const <String, DVCaptureAnswer>{}))
        .withSession(dvStandInSession, apiBasePath: dvApiBasePathOf(projectRoot));

/// The path the project's backend is served under (`dvApiBasePath` in the
/// generated client), where the session client asks who is signed in; empty
/// when there is no generated client.
String dvApiBasePathOf(String projectRoot) {
  final File config = File(p.join(projectRoot, 'lib', 'dartvel_client', 'dartvel_config.g.dart'));
  if (!config.existsSync()) return '';
  return RegExp(r"dvApiBasePath\s*=\s*'([^']*)'").firstMatch(config.readAsStringSync())?.group(1) ?? '';
}

/// Whether the signed-in capture of [route] is its page: the browser ended
/// on [landedAt] (an address, query and trailing slash ignored) and the page
/// made no data call nobody answered ([unanswered], `METHOD /path`).
///
/// The framework's own calls are not the page's data and every page makes
/// them: the session check, `/_dartvel/...` (published pages) and
/// `.../_dv/...` (module state), and a fetch of the page's own address.
/// Each has an answer the app copes with when unanswered.
bool dvKeepSignedInCapture({
  required String route,
  required String landedAt,
  required List<String> unanswered,
}) {
  String trim(String path) {
    final String bare = Uri.parse(path).path.replaceAll(RegExp(r'/+$'), '');
    return bare.isEmpty ? '/' : bare;
  }

  return trim(landedAt) == trim(route) && dvSignedInDataCalls(route, unanswered).isEmpty;
}

/// The calls in [unanswered] a page drew its data from: every one but the
/// framework's own (see [dvKeepSignedInCapture]).
List<String> dvSignedInDataCalls(String route, List<String> unanswered) => <String>[
      for (final String call in unanswered)
        if (!_frameworkCall(route, call)) call,
    ];

bool _frameworkCall(String route, String call) {
  final int space = call.indexOf(' ');
  final String path = Uri.parse(space < 0 ? call : call.substring(space + 1)).path;
  final String bare = path.replaceAll(RegExp(r'/+$'), '');
  return path.endsWith('/auth/session') ||
      path.startsWith('/_dartvel/') ||
      path.contains('/_dv/') ||
      (bare.isEmpty ? '/' : bare) == route;
}

/// [page] for a guarded route: as it is when the build captured it, and
/// otherwise the app shell with [navigation] as links and the page's
/// declared title and description -- never the source-literal lines.
DVRoutePage dvGuardedRoutePage(DVRoutePage page, {required Map<String, String> navigation}) {
  final String? html = page.html;
  if (html != null && html.trim().isNotEmpty) return page;
  final Map<String, Object?> json = page.toJson()
    ..['html'] = dvGuardedShellDocument(
      route: page.route,
      title: page.title,
      description: page.description,
      navigation: navigation,
    )
    ..['text'] = const <String>[];
  return DVRoutePage.fromJson(json);
}
