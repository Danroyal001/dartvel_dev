// A page whose data holds a form (DVDocumentBlock.form) is served with this
// request's parts: a fresh form stamp every time, and after a refused post
// what was typed and what was wrong, from the request's session. Pages with
// no form touch neither the session nor the stamps.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:dartvel_shelf/src/ssr_helper.dart';
import 'package:test/test.dart';

final Uri _origin = Uri.parse('http://127.0.0.1:8740');

Directory _site({String? streaming}) {
  final Directory root = Directory.systemTemp.createTempSync('dv-ssr-form-');
  File('${root.path}/index.html').writeAsStringSync(
      '<!DOCTYPE html><html><head><meta charset="UTF-8"><title>App</title></head><body></body></html>');
  File('${root.path}/dartvel_routes.json').writeAsStringSync(jsonEncode(<String, Object?>{
    'siteUrl': 'https://example.com',
    if (streaming != null) 'server': <String, Object?>{'streaming': streaming},
    'routes': <String, Object?>{
      '/': <String, Object?>{'title': 'Home', 'text': <String>['Welcome']},
      '/contact': <String, Object?>{'title': 'Contact', 'text': <String>['Get in touch']},
    },
  }));
  return root;
}

const DVDocumentForm _form = DVDocumentForm(
  action: '/contact/send',
  submit: 'Send message',
  fields: <DVDocumentField>[DVDocumentField('name', 'Your name', required: true)],
);

DVPageData? _data(DVPageRequest request) => request.pattern == '/contact'
    ? const DVPageData(title: 'Get in touch', document: <DVDocumentBlock>[DVDocumentBlock.form(_form)])
    : const DVPageData(title: 'Home', document: <DVDocumentBlock>[DVDocumentBlock.paragraph('Welcome')]);

Request _visitor(String path, {String? cookie}) => Request(
      method: 'GET',
      url: _origin.replace(path: path),
      headers: Headers(<String, String>{'host': 'example.com', 'accept': 'text/html', if (cookie != null) 'cookie': cookie}),
      bodyStream: const Stream<List<int>>.empty(),
    );

String? _stamp(String html) => RegExp('name="${DVFormPosts.stampField}" value="([^"]+)"').firstMatch(html)?.group(1);

void main() {
  late Directory root;
  setUp(() {
    dvPurgeRenderedPages();
    DVSessionDataStore.current = DVMemorySessionDataStore();
    DVFormProtection.install(DVFormProtection(stamps: DVFormStamps(keys: DVSigningKeys.single('k' * 40))));
    root = _site();
  });
  tearDown(() {
    root.deleteSync(recursive: true);
    DVFormProtection.uninstall();
  });

  test('every request for the form gets a stamp of its own and the page it goes back to', () async {
    final String first = await (await handleSsrFallback(_visitor('/contact'), root.path, pageData: _data)).body!.text();
    final String second = await (await handleSsrFallback(_visitor('/contact'), root.path, pageData: _data)).body!.text();
    expect(first, contains('<form method="post" action="/api/contact/send"'));
    expect(_stamp(first), isNotNull);
    expect(_stamp(second), isNotNull);
    expect(_stamp(first), isNot(_stamp(second)));
    expect(first, contains('name="${DVFormPosts.backField}" value="/contact"'));
  });

  test('after a refused post the form is drawn with what was typed and each refusal, once', () async {
    final Request posted = Request(
      method: 'POST',
      url: _origin.replace(path: '/api/contact/send'),
      headers: Headers(<String, String>{'host': 'example.com', 'content-type': 'application/x-www-form-urlencoded'}),
      bodyStream: const Stream<List<int>>.empty(),
    );
    final Response refused = await dvWithRequestSession<Response>(
      posted,
      () => DVFormPosts.refused(posted, <String, String>{'name': 'Ada', DVFormPosts.backField: '/contact'},
          message: 'Check the fields marked below.',
          errors: DVErrorBag(const <String, List<String>>{'name': <String>['Enter your whole name.']})),
    );
    final String cookie = refused.headers.get('set-cookie')!.split(';').first;

    final String again = await (await handleSsrFallback(_visitor('/contact', cookie: cookie), root.path, pageData: _data)).body!.text();
    expect(again, contains('value="Ada"'));
    expect(again, contains('Enter your whole name.'));
    expect(again, contains('Check the fields marked below.'));

    final String later = await (await handleSsrFallback(_visitor('/contact', cookie: cookie), root.path, pageData: _data)).body!.text();
    expect(later, isNot(contains('Enter your whole name.')), reason: 'flash data lasts one request');
  });

  test('a page with no form sets no cookie and carries no stamp', () async {
    final Response home = await handleSsrFallback(_visitor('/'), root.path, pageData: _data);
    expect(home.headers.get('set-cookie'), isNull);
    expect(_stamp(await home.body!.text()), isNull);
  });

  test('a site that sends the head first still draws the form with its stamp', () async {
    root.deleteSync(recursive: true);
    root = _site(streaming: 'shell');
    final String html = await (await handleSsrFallback(_visitor('/contact'), root.path, pageData: _data)).body!.text();
    expect(html, contains('<form method="post"'));
    expect(_stamp(html), isNotNull);
  });
}
