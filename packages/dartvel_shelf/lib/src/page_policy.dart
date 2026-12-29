import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart' show dvMinifyHtml, dvPageContentSecurityPolicy;
import 'package:dartvel_core/framework.dart' show dvRevealScript, dvWebOtpScript;
import 'package:dartvel_core/http.dart';

import 'site_files.dart' show dvSiteText;

/// The step that gives a page its Content-Security-Policy, from
/// dartvel.security.pageCsp: the policy with its 'inline-scripts' source
/// replaced by the hash of every inline script the page carries.
///
/// One step for the deployed binary's serve() and for `dartvel dev
/// --release`, so the preview sends the policy production sends. Only an HTML
/// response gets it, and one that set its own policy keeps that.
typedef DVPagePolicy = Future<Response> Function(Response response);

/// The [DVPagePolicy] for [policy], with the scripts of [spaRoot]'s shell
/// (as built and as minified) allowed too, so a streamed page whose inline
/// scripts come after its first part is still covered. Null when [policy]
/// is: no policy is sent.
DVPagePolicy? dvPagePolicy(String? policy, String? spaRoot) {
  if (policy == null) return null;
  final List<String> shellScripts = <String>[
    if (spaRoot != null)
      if (dvSiteText(spaRoot, 'index.html') case final String shell) ...<String>[shell, dvMinifyHtml(shell)],
  ];
  return (Response response) async {
    if (response.headers.has('content-security-policy') ||
        !(response.headers.get('content-type') ?? '').toLowerCase().startsWith('text/html')) {
      return response;
    }
    // A 304 has no body to read scripts from, and the browser would replace
    // the stored page's policy with what it carries (RFC 9111 4.3.4): every
    // revalidated repeat visit then refused the page's own scripts. Sent
    // without one, the policy made from the body stays.
    if (response.status == 304) return response;
    return _withPagePolicy(response, policy, shellScripts);
  };
}

/// [response] with its Content-Security-Policy worked out from the HTML it
/// carries. A whole body is read and sent on unchanged; a streamed one is held
/// only until its first part arrives (its head, with the page's own scripts),
/// with the shell's scripts added for anything later. Headers are not on the
/// wire until this returns, so the header can still be set.
Future<Response> _withPagePolicy(Response response, String policy, List<String> shellScripts) async {
  final Stream<List<int>>? body = response.body?.stream;
  if (body == null) {
    response.headers.set('content-security-policy', dvPageContentSecurityPolicy(policy, '', extraHtml: shellScripts));
    return response;
  }
  if (!response.isStream) {
    final List<int> bytes = <int>[for (final List<int> chunk in await body.toList()) ...chunk];
    response.headers.set('content-security-policy',
        dvPageContentSecurityPolicy(policy, utf8.decode(bytes, allowMalformed: true), extraHtml: shellScripts));
    return Response(response.status, headers: response.headers, body: Stream<List<int>>.value(bytes));
  }
  final StreamIterator<List<int>> parts = StreamIterator<List<int>>(body);
  final List<int> first = await parts.moveNext() ? parts.current : const <int>[];
  response.headers.set('content-security-policy',
      dvPageContentSecurityPolicy(policy, utf8.decode(first, allowMalformed: true), extraHtml: <String>[
        ...shellScripts,
        // The password eye's script sits beside each password field, and the
        // WebOTP script beside a texted code's field, in the body a stream
        // may send after its first part. Their text is the same on every
        // page, so they are allowed without being read there.
        '<script>$dvRevealScript</script>',
        '<script>$dvWebOtpScript</script>',
      ]));
  Stream<List<int>> rest() async* {
    yield first;
    while (await parts.moveNext()) {
      yield parts.current;
    }
  }
  return Response(response.status, headers: response.headers, body: rest(), isStream: true);
}
