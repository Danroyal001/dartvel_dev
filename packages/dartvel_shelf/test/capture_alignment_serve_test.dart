// The server says each visitor's own values in the page the build captured
// from the project's capture answers: it reads the same GET endpoints again
// through the application, as that visitor (their cookies, their hotel's
// host), and lines the answers up with the sample's (dvAlignCaptureData in
// dartvel_core). Nothing but a recorded GET is ever called, an answer is
// kept as long as its own Cache-Control says, and a slow or failing answer
// leaves the page as it always was: the sample's values left out.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:dartvel_shelf/src/capture_answers_serving.dart';
import 'package:dartvel_shelf/src/ssr_helper.dart';
import 'package:test/test.dart';

final Uri _origin = Uri.parse('http://127.0.0.1:8740');

Map<String, Object?> _site(String name) => <String, Object?>{
      'hotel': <String, Object?>{'name': name, 'phone': name == 'Akwa Garden Hotel' ? '0800 000 0100' : '0803 555 0199'},
    };

const String _laidOut = '<div class="dvl"><style class="dvl-style">'
    '@media screen and (scripting:enabled){html:not([data-dv-app]):not([data-dv-plain]){'
    '#dvr0{left:20px;top:20px;width:300px;height:30px}#dvr1{left:20px;top:60px;width:300px;height:20px}}}</style>'
    '<div class="dvp" aria-hidden="true"></div>'
    '<h1><span id="dvr0">Akwa Garden Hotel</span></h1>\n'
    '<p><span id="dvr1">Call 0800 000 0100</span></p>\n'
    '</div>';

Directory _project() {
  final Map<String, Object?> sample = <String, Object?>{'GET /api/core/site': _site('Akwa Garden Hotel')};
  final Directory root = Directory.systemTemp.createTempSync('dv-capture-align-');
  File('${root.path}/index.html').writeAsStringSync(
      '<!DOCTYPE html><html><head><meta charset="UTF-8"><title>App</title><style id="dartvel-ssr-first"></style></head><body></body></html>');
  File('${root.path}/dartvel_routes.json').writeAsStringSync(jsonEncode(<String, Object?>{
    'siteUrl': 'https://example.com',
    'captureAnswers': sample,
    'routes': <String, Object?>{
      '/': <String, Object?>{
        'title': 'Home',
        'page': DVRoutePage(route: '/', title: 'Home', html: dvMarkCaptureData(_laidOut, dvCaptureSampleValues(sample.values))).toJson(),
      },
    },
  }));
  return root;
}

Request _visitor(String host) => Request(
      method: 'GET',
      url: _origin.replace(path: '/'),
      headers: Headers(<String, String>{'host': host, 'cookie': 'dv_session=abc', 'accept': 'text/html'}),
      bodyStream: const Stream<List<int>>.empty(),
    );

Future<String> _text(Response response) async => utf8.decode(await response.body?.bytes() ?? <int>[]);

void main() {
  late Directory root;
  late List<Request> calls;
  Duration delay = Duration.zero;

  Future<Response> app(Request request) async {
    calls.add(request);
    await Future<void>.delayed(delay);
    final String host = request.headers.get('host') ?? '';
    if (request.method != 'GET' || request.url.path != '/api/core/site') {
      return Response(404, headers: Headers(), body: const Stream<List<int>>.empty());
    }
    return Response(
      200,
      headers: Headers()
        ..set('content-type', 'application/json')
        ..set('cache-control', 'private, max-age=60'),
      body: Stream<List<int>>.value(utf8.encode(jsonEncode(_site(host.startsWith('ibom') ? 'Ibom Rest' : 'Akwa Garden Hotel')))),
    );
  }

  setUp(() {
    dvPurgeRenderedPages();
    dvForgetCaptureAnswers();
    root = _project();
    calls = <Request>[];
    delay = Duration.zero;
  });
  tearDown(() => root.deleteSync(recursive: true));

  test("another hotel's visitor is sent the captured page saying that hotel", () async {
    final String page = await _text(await dvServingApp(app, () => dvServePage(_visitor('ibom.example.com'), root.path)));
    expect(page, contains('Ibom Rest'));
    expect(page, contains('Call 0803 555 0199'));
    expect(page, isNot(contains('Akwa')));
    expect(page, isNot(contains('0800')));
  });

  test("the answers are read as the visitor: their host and cookies, a GET, nothing else", () async {
    await dvServingApp(app, () => dvServePage(_visitor('ibom.example.com'), root.path));
    expect(calls, hasLength(1));
    expect(calls.single.method, 'GET');
    expect(calls.single.url.path, '/api/core/site');
    expect(calls.single.headers.get('host'), 'ibom.example.com');
    expect(calls.single.headers.get('cookie'), 'dv_session=abc');
  });

  test('an answer is kept as long as its Cache-Control says', () async {
    await dvServingApp(app, () => dvServePage(_visitor('ibom.example.com'), root.path));
    dvPurgeRenderedPages();
    await dvServingApp(app, () => dvServePage(_visitor('ibom.example.com'), root.path));
    expect(calls, hasLength(1));
  });

  test('an answer slower than the page may wait leaves the page as it was, without the sample', () async {
    delay = const Duration(seconds: 5);
    final String page = await _text(await dvServingApp(app, () => dvServePage(_visitor('ibom.example.com'), root.path)));
    expect(page, isNot(contains('Ibom Rest')));
    expect(page, isNot(contains('Akwa')));
  });
}
