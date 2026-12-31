/// Representative answers a project gives the build's capture for the calls
/// its pages make (gap H12).
///
/// The capture runs the built app with no backend. A page that draws from its
/// data (a hotel's name, its rooms, a school's courses) was captured in its
/// loading or empty state, so its SSR-first layout had none of the rows a
/// reader sees and the app's first frame moved everything. With
/// `capture/answers.json` the capture gets the answers the project chose, and
/// the page is captured with its rows.
///
/// The answers are representative, not true: what each answer says is
/// marked in the captured page as data (`dvMarkCaptureData`, dartvel_core),
/// and at request time a data word is only served when the request's own
/// page data says it (`dvKeepConfirmedData`). Nothing from this file reaches
/// a reader as fact.
///
/// ```json
/// {
///   "GET /api/core/site": {"body": {"name": "Sample Hotel"}},
///   "GET /api/rooms/types?all": {"body": [{"name": "Deluxe"}]},
///   "GET /api/rooms/photo": {"file": "room.jpg"},
///   "POST /api/core/stats": {"status": 201, "body": {"ok": true}}
/// }
/// ```
///
/// A key with a query answers only that query; a key without one answers
/// the path with any query. `file` is read from the `capture/` folder.
library;

import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show dvCaptureSampleIds, dvCaptureSampleValues;
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart' as shelf;

/// The folder beside `pubspec.yaml` that holds the capture's answers.
const String dvCaptureAnswersFolder = 'capture';

/// The file in [dvCaptureAnswersFolder] that lists them.
const String dvCaptureAnswersFile = 'answers.json';

/// One answer: a status and a JSON body, or a file.
final class DVCaptureAnswer {
  const DVCaptureAnswer({this.status = 200, this.body, this.file});

  final int status;
  final Object? body;

  /// An absolute path, or null for a JSON body.
  final String? file;
}

/// The answers of one project, by `METHOD /path[?query]`.
final class DVCaptureAnswers {
  DVCaptureAnswers(this.answers);

  /// The project's answers, or null when it has none.
  ///
  /// Throws a [FormatException] naming the file when it is not a JSON object
  /// of answers: a typo there would otherwise capture every page empty again
  /// without a word.
  static DVCaptureAnswers? load(String projectRoot) {
    final String folder = p.join(projectRoot, dvCaptureAnswersFolder);
    final File file = File(p.join(folder, dvCaptureAnswersFile));
    if (!file.existsSync()) return null;
    final Object? json = jsonDecode(file.readAsStringSync());
    if (json is! Map) {
      throw FormatException('${file.path} must be a JSON object of "METHOD /path": answer.');
    }
    final Map<String, DVCaptureAnswer> answers = <String, DVCaptureAnswer>{};
    for (final MapEntry<Object?, Object?> entry in json.entries) {
      final String key = '${entry.key}'.trim();
      final Object? value = entry.value;
      final List<String> parts = key.split(RegExp(r'\s+'));
      if (parts.length != 2 || !parts[1].startsWith('/') || value is! Map) {
        throw FormatException('${file.path}: "$key" must be "METHOD /path" with an object answer.');
      }
      final Object? named = value['file'];
      answers['${parts[0].toUpperCase()} ${parts[1]}'] = DVCaptureAnswer(
        status: (value['status'] as num?)?.toInt() ?? 200,
        body: value['body'],
        file: named is String ? p.join(folder, named) : null,
      );
    }
    return DVCaptureAnswers(answers);
  }

  final Map<String, DVCaptureAnswer> answers;

  /// Whether [key] is the answer that says who is signed in: the session
  /// client's start-up restore asks `GET <api>/auth/session`
  /// (`DV.Auth.restore`), under whatever API path the project serves.
  static bool isSessionKey(String key) => key.startsWith('GET ') && key.endsWith('/auth/session');

  /// These answers with nobody signed in: what the public pass opens every
  /// page with, since a public page is what somebody signed out sees.
  DVCaptureAnswers withoutSession() => DVCaptureAnswers(<String, DVCaptureAnswer>{
        for (final MapEntry<String, DVCaptureAnswer> answer in answers.entries)
          if (!isSessionKey(answer.key)) answer.key: answer.value,
      });

  /// These answers with [session] signed in at `GET <apiBasePath>/auth/session`,
  /// unless they already say who is.
  DVCaptureAnswers withSession(Map<String, Object?> session, {String apiBasePath = ''}) {
    if (answers.keys.any(isSessionKey)) return this;
    final String base = apiBasePath.replaceAll(RegExp(r'/+$'), '');
    final String key = 'GET ${base.isEmpty || base.startsWith('/') ? base : '/$base'}/auth/session';
    return DVCaptureAnswers(<String, DVCaptureAnswer>{...answers, key: DVCaptureAnswer(body: session)});
  }

  /// The session answer as the server reads it again for a signed-in
  /// visitor (`captureSession` in the manifest), or nothing.
  Map<String, Object?> get session => <String, Object?>{
        for (final MapEntry<String, Object?> answer in readable.entries)
          if (isSessionKey(answer.key)) answer.key: answer.value,
      };

  /// The answers a server may read again for each request, by
  /// `GET /path[?query]`: those to GET with a JSON body. A web-server build
  /// carries them, so the server can line the request's own answers up
  /// with the sample's (dvAlignCaptureData in dartvel_core). A call with
  /// any other method may change something, and is never made again.
  Map<String, Object?> get readable => <String, Object?>{
        for (final MapEntry<String, DVCaptureAnswer> answer in answers.entries)
          if (answer.key.startsWith('GET ') && answer.value.file == null && answer.value.status == 200 && answer.value.body != null)
            answer.key: answer.value.body,
      };

  /// The answer for [method] and [uri], or null.
  DVCaptureAnswer? answerFor(String method, Uri uri) {
    final String path = uri.path.startsWith('/') ? uri.path : '/${uri.path}';
    final String verb = method.toUpperCase();
    if (uri.query.isNotEmpty) {
      final DVCaptureAnswer? exact = answers['$verb $path?${uri.query}'];
      if (exact != null) return exact;
    }
    return answers['$verb $path'];
  }

  /// Every string and number the answers' bodies say, longest first: what
  /// the capture marks as data in the page it draws from them. A string of
  /// several lines is also each of its lines (a page draws them one by one).
  /// A number is its digits, and a whole number of 100 or more is also its
  /// hundredth, for an amount kept in kobo or cents: a price of 3500000 is
  /// drawn as "₦35,000". A lone lower-case token (`core`, `type-standard`,
  /// `system`) is an id or a setting, not words a page shows, and is left out.
  List<String> get values => dvCaptureSampleValues(<Object?>[for (final DVCaptureAnswer answer in answers.values) answer.body]);

  /// The id-like texts of the answers (a photo's id): a picture whose address
  /// carries one is the sample's, and is marked so it is never served as it is.
  List<String> get ids => dvCaptureSampleIds(<Object?>[for (final DVCaptureAnswer answer in answers.values) answer.body]);


  /// The answer as a response, or null when there is none.
  shelf.Response? respond(shelf.Request request) {
    final DVCaptureAnswer? answer = answerFor(request.method, request.requestedUri);
    if (answer == null) return null;
    final String? path = answer.file;
    if (path != null) {
      final File file = File(path);
      if (!file.existsSync()) return shelf.Response.notFound('');
      return shelf.Response(answer.status, body: file.readAsBytesSync(), headers: <String, String>{
        'content-type': _contentType(path),
        'cache-control': 'no-store',
      });
    }
    return shelf.Response(answer.status, body: jsonEncode(answer.body), headers: <String, String>{
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    });
  }
}

String _contentType(String path) => switch (p.extension(path).toLowerCase()) {
  '.jpg' || '.jpeg' => 'image/jpeg',
  '.png' => 'image/png',
  '.webp' => 'image/webp',
  '.gif' => 'image/gif',
  '.svg' => 'image/svg+xml',
  '.json' => 'application/json; charset=utf-8',
  '.txt' => 'text/plain; charset=utf-8',
  _ => 'application/octet-stream',
};
