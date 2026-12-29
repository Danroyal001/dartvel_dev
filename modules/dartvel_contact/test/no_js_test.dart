// The contact form with scripting off: the server-rendered page is a real
// form posting to contactSend, carrying the framework's form proof, and an
// accepted send goes on to the thank-you page at its own address.
import 'dart:io';

import 'package:dartvel_contact/backend/page_data/index.dart';
import 'package:dartvel_contact/dartvel_contact.dart';
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Future<DVPageData> resolve(String own, String pattern) async =>
    (await dartvelRoutePageData[own]!(DVPageRequest(path: pattern, pattern: pattern, params: const <String, String>{})))!;

void main() {
  test('the page is a form posting to contactSend, each field the function\'s own parameter', () async {
    final DVPageData data = await resolve('/', '/contact');
    final DVDocumentForm form = data.document.singleWhere((DVDocumentBlock block) => block.form != null).form!;
    expect(form.action, '/contact/send');
    expect(form.fields.map((DVDocumentField field) => field.name), <String>['name', 'email', 'subject', 'message']);
    expect(form.fields.map((DVDocumentField field) => field.label), <String>['Your name', 'Your email', 'Subject (optional)', 'Message']);
    expect(form.fields[1].type, 'email');
    expect(form.fields[3].type, 'textarea');
    expect(form.fields[2].required, isFalse);
    expect(form.submit, 'Send message');
    expect(form.next, '/contact/sent', reason: 'the thank-you page, under wherever the module is mounted');
  });

  test('mounted at the root, the thank-you page is /sent', () async {
    final DVPageData data = await resolve('/', '/');
    expect(data.document.singleWhere((DVDocumentBlock block) => block.form != null).form!.next, '/sent');
  });

  test('the thank-you page has its own address, the success words and a way back to the form', () async {
    final DVPageData data = await resolve('/sent', '/contact/sent');
    expect(data.title, 'Thank you. Your message has been sent.');
    final DVDocumentBlock back = data.document.singleWhere((DVDocumentBlock block) => block.kind == 'link');
    expect(back.text, 'Send another message');
    expect(back.href, '/contact');
  });

  test('a result tells a plain post what to do: on when sent, back with each field\'s problem when not', () {
    const DVFormAnswer sent = ContactResult(sent: true, message: 'Thank you.');
    const DVFormAnswer wrong = ContactResult(problems: <String, String>{'name': 'Enter your name.'}, message: 'Check the fields marked below.');
    expect(sent.accepted, isTrue);
    expect(wrong.accepted, isFalse);
    expect(wrong.fieldErrors, <String, String>{'name': 'Enter your name.'});
    expect(wrong.message, 'Check the fields marked below.');
  });

  test('contactSend requires the form proof of every caller', () {
    final String routes = File('.dart_tool/dartvel_backend_routes.g.dart').readAsStringSync();
    final int at = routes.indexOf("'/contact/send'");
    expect(at, greaterThan(-1));
    final String route = routes.substring(at, routes.indexOf('router.', at));
    expect(route, contains('core.DVFormProtection.guard(req, required: true, anyCaller: true'));
  });
}
