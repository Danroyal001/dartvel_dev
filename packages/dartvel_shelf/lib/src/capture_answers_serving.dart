// The project's capture answers read again for each visitor.
//
// A web-server build captured each page from the project's capture answers
// (capture/answers.json), so a captured page says the sample's values. The
// build carries those answers in its manifest (`captureAnswers`: each
// `GET /path` with its JSON body). For a visitor, the server reads the same
// endpoints through the application itself, as that visitor -- their host,
// so their tenant, and their cookies, so their session -- and the page is
// lined up with them (DVRoutePage.saying in dartvel_core). Only a GET the
// build recorded is ever made; a response is kept as long as its own
// Cache-Control allows; and the whole read is time-boxed, so a slow or
// failing endpoint leaves the page as it always was.
import 'dart:async';
import 'dart:convert';

import 'package:dartvel_core/http.dart';

/// The application a page is served for, as the server's handler: what the
/// capture answers are read from again.
typedef DVAppHandler = Future<Response> Function(Request request);

const Symbol _appKey = #dartvel.captureAnswers.app;

/// [body] run with [app] as the application whose endpoints a page's capture
/// answers are read from again. The server wraps each page it serves in it.
Future<T> dvServingApp<T>(DVAppHandler app, Future<T> Function() body) =>
    runZoned(body, zoneValues: <Object?, Object?>{_appKey: app});

/// How long the reads for one page may take together. Past it the page is
/// served as it always was.
Duration dvCaptureAnswersTimeBox = const Duration(milliseconds: 1500);

final Map<String, (DateTime, Object?)> _kept = <String, (DateTime, Object?)>{};
const int _keepAtMost = 2000;

/// Forget every kept answer.
void dvForgetCaptureAnswers() => _kept.clear();

/// What a request's headers say about who is asking; never what it accepts.
const Set<String> _notCarried = <String>{
  'accept', 'accept-encoding', 'content-length', 'content-type', 'if-none-match',
  'if-modified-since', 'range', 'if-range', 'upgrade', 'connection', 'te',
};

/// [sample]'s endpoints read as [request]'s visitor, by the same keys; null
/// when no application is serving (outside [dvServingApp]), when one of them
/// does not answer 200 with JSON, or when they take longer than
/// [dvCaptureAnswersTimeBox].
Future<Map<String, Object?>?> dvReadCaptureAnswers(Request request, Map<String, Object?> sample) async {
  final Object? app = Zone.current[_appKey];
  if (app is! DVAppHandler || sample.isEmpty) return null;
  final Map<String, String> headers = <String, String>{
    for (final MapEntry<String, String> header in request.headers.singleValueMap.entries)
      if (!_notCarried.contains(header.key.toLowerCase())) header.key: header.value,
    'accept': 'application/json',
  };
  final String who = '${headers['host'] ?? ''}|${headers['cookie'] ?? ''}|${headers['authorization'] ?? ''}';
  Future<Object?> read(String key) async {
    final List<String> parts = key.split(' ');
    if (parts.length != 2 || parts.first != 'GET' || !parts.last.startsWith('/')) throw const FormatException('not a GET');
    final String kept = '$key|$who';
    final (DateTime, Object?)? found = _kept[kept];
    if (found != null && found.$1.isAfter(DateTime.now())) return found.$2;
    final Uri target = Uri.parse(parts.last);
    final Response response = await app(Request(
      method: 'GET',
      url: request.url.replace(path: target.path, query: target.hasQuery ? target.query : null),
      headers: Headers(headers),
      bodyStream: const Stream<List<int>>.empty(),
    ));
    final List<int> bytes = await response.body?.bytes() ?? <int>[];
    if (response.status != 200) throw StateError('$key answered ${response.status}');
    final Object? json = jsonDecode(utf8.decode(bytes));
    final Duration? keep = _keepFor(response.headers.get('cache-control'));
    if (keep != null) {
      if (_kept.length >= _keepAtMost) _kept.remove(_kept.keys.first);
      _kept[kept] = (DateTime.now().add(keep), json);
    }
    return json;
  }

  try {
    final List<String> keys = sample.keys.toList();
    final List<Object?> answers = await Future.wait(<Future<Object?>>[for (final String key in keys) read(key)]).timeout(dvCaptureAnswersTimeBox);
    return <String, Object?>{for (int index = 0; index < keys.length; index++) keys[index]: answers[index]};
  } on Object {
    return null;
  }
}

/// How long a response may be kept, from its Cache-Control: its max-age
/// (`s-maxage` first), and nothing for no-store or no-cache.
Duration? _keepFor(String? cacheControl) {
  if (cacheControl == null) return null;
  final String said = cacheControl.toLowerCase();
  if (said.contains('no-store') || said.contains('no-cache')) return null;
  final RegExpMatch? age = RegExp(r's-maxage=(\d+)').firstMatch(said) ?? RegExp(r'max-age=(\d+)').firstMatch(said);
  final int? seconds = age == null ? null : int.tryParse(age.group(1)!);
  return seconds == null || seconds <= 0 ? null : Duration(seconds: seconds);
}
