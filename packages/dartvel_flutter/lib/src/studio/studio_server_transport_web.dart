/// Studio's transport in the browser: fetch(), relative to the page, which
/// is served at the admin mount.
///
/// Relative because the mount is the project's to move. The document's base
/// is the mount, so `api/models` resolves to `<mount>/api/models` wherever
/// that is, and nothing here repeats the path.
library;

import 'dart:convert';
import 'dart:js_interop';

import 'package:dartvel_core/framework.dart' show dvFormProofHeaders;
import 'package:web/web.dart' as web;

import 'studio_server.dart' show DVStudioReply;

Future<DVStudioReply> dvStudioSend(
  String method,
  String path, {
  Object? body,
  required String csrf,
}) async {
  final web.Headers headers = web.Headers()
    ..set('accept', 'application/json')
    ..set('x-dartvel-csrf-token', csrf);
  if (body != null) headers.set('content-type', 'application/json');
  // The honeypot, stamp and challenge of a form submitting now (Studio's
  // sign-in), as every client of the application's own server sends them.
  for (final MapEntry<String, String> proof in dvFormProofHeaders().entries) {
    headers.set(proof.key, proof.value);
  }
  final web.Response response = await web.window
      .fetch(
        path.toJS,
        web.RequestInit(
          method: method,
          headers: headers,
          // The session cookie, and only to this origin.
          credentials: 'same-origin',
          cache: 'no-store',
          body: body == null ? null : jsonEncode(body).toJS,
        ),
      )
      .toDart;
  final String text = (await response.text().toDart).toDart;
  Object? decoded;
  try {
    decoded = text.isEmpty ? null : jsonDecode(text);
  } on FormatException {
    // A file the server sent on purpose -- a list downloaded as a
    // spreadsheet -- is its text, not a failed reply.
    final String type = response.headers.get('content-type') ?? '';
    if (response.status < 400 && !type.contains('json')) {
      return DVStudioReply(response.status, text);
    }
    decoded = <String, Object?>{
      'error': 'http_${response.status}',
      'message': 'The server answered ${response.status}.',
    };
  }
  return DVStudioReply(response.status, decoded);
}
