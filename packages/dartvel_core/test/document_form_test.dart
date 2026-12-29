// A server-rendered form that posts to a backend function with scripting off.
//
// The page's data names the form (DVDocumentBlock.form): which function it
// posts to, its fields and where an accepted send goes. The server writes it
// as a real <form>, with the request's own parts -- a fresh form stamp, what
// was typed and refused last time, the words a refusal earned -- and the
// generated route answers a browser's plain post with a redirect
// (DVFormPosts), so the page is drawn again or the thank-you page shown,
// through the one render path.
import 'dart:convert';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

const DVDocumentForm contactForm = DVDocumentForm(
  action: '/contact/send',
  next: '/contact/sent',
  submit: 'Send message',
  fields: <DVDocumentField>[
    DVDocumentField('name', 'Your name', required: true, autocomplete: 'name'),
    DVDocumentField('email', 'Your email', type: 'email', required: true, autocomplete: 'email'),
    DVDocumentField('message', 'Message', type: 'textarea', required: true),
  ],
);

Request post(
  Map<String, String> fields, {
  Map<String, String> headers = const <String, String>{},
  String type = 'application/x-www-form-urlencoded',
}) =>
    Request(
      method: 'POST',
      url: Uri.parse('http://localhost:8080/api/contact/send'),
      headers: Headers(<String, String>{
        'content-type': type,
        'host': 'localhost:8080',
        ...headers,
      }),
      bodyStream: Stream<List<int>>.value(utf8.encode(Uri(queryParameters: fields).query)),
    );

class Answer implements DVFormAnswer {
  const Answer({this.accepted = false, this.fieldErrors = const <String, String>{}, this.message = ''});
  @override
  final bool accepted;
  @override
  final Map<String, String> fieldErrors;
  @override
  final String message;
}

String? cookieFrom(Response response) => response.headers.get('set-cookie')?.split(';').first;

Request page({String? cookie}) => Request(
      method: 'GET',
      url: Uri.parse('http://localhost:8080/contact'),
      headers: Headers(<String, String>{if (cookie != null) 'cookie': cookie}),
      bodyStream: const Stream<List<int>>.empty(),
    );

void main() {
  setUp(() => DVSessionDataStore.current = DVMemorySessionDataStore());
  tearDown(() {
    DVSessionDataStore.current = DVMemorySessionDataStore();
    DVFormProtection.uninstall();
  });

  group('DVDocumentBlock.form', () {
    test('is a real form posting to the function under the API base, each field labelled', () {
      final String html = const DVDocumentBlock.form(contactForm).toHtml();
      expect(html, contains('<form method="post" action="/api/contact/send"'));
      expect(html, contains('<label for="dv-form-name">Your name</label>'));
      expect(html, contains('<input id="dv-form-name" type="text" name="name"'));
      expect(html, contains('autocomplete="email"'));
      expect(html, contains('<textarea id="dv-form-message" name="message"'));
      expect(html, contains('aria-required="true"'));
      expect(html, contains('<button type="submit">Send message</button>'));
      expect(html, contains('name="${DVFormPosts.nextField}" value="/contact/sent"'));
      // A browser's own required-field bubble would stop the post before the
      // server could say what is wrong in the app's words.
      expect(html, isNot(contains(' required')));
    });

    test('keeps the app\'s takeover: each input carries its label as data-dv-field, and the honeypot is there', () {
      final String html = const DVDocumentBlock.form(contactForm).toHtml();
      expect(html, contains('data-dv-field="Your name"'));
      expect(html, contains('class="dv-trap"'));
      expect(html, contains('name="${DVFormPosts.trapField}"'));
    });

    test('carries the request\'s stamp, what was typed and each refusal next to its field', () {
      final String html = dvRenderWithDocumentForm(
        DVDocumentFormState(
          stamp: 'v1.k.1.nonce.sig',
          back: '/contact',
          values: const <String, Object?>{'name': 'Ada <script>', 'message': 'Hello\nthere'},
          errors: DVErrorBag(const <String, List<String>>{'email': <String>['Enter an email address like name@example.com.']}),
          message: 'Check the fields marked below.',
        ),
        () => const DVDocumentBlock.form(contactForm).toHtml(),
      );
      expect(html, contains('name="${DVFormPosts.stampField}" value="v1.k.1.nonce.sig"'));
      expect(html, contains('name="${DVFormPosts.backField}" value="/contact"'));
      expect(html, contains('value="Ada &lt;script&gt;"'));
      expect(html, contains('>Hello\nthere</textarea>'));
      expect(html, contains('aria-invalid="true"'));
      expect(html, contains('aria-describedby="dv-form-email-error"'));
      expect(html, contains('<span id="dv-form-email-error" class="dv-form-error">Enter an email address like name@example.com.</span>'));
      expect(html, contains('role="alert"'));
      expect(html, contains('Check the fields marked below.'));
    });

    test('goes through the JSON a shared page cache keeps', () {
      const DVPageData data = DVPageData(title: 'Get in touch', document: <DVDocumentBlock>[DVDocumentBlock.form(contactForm)]);
      final DVPageData back = DVPageData.fromJson(jsonDecode(jsonEncode(data.toJson())) as Map<String, Object?>);
      expect(back.document.single.toHtml(), const DVDocumentBlock.form(contactForm).toHtml());
    });

    test('a page whose document holds a form is the data\'s document, never the captured page', () {
      const DVPageData data = DVPageData(title: 'Get in touch', document: <DVDocumentBlock>[DVDocumentBlock.form(contactForm)]);
      const String shell = '<html><head><title>x</title></head><body></body></html>';
      final String html = dvRenderPage(shell: shell, path: '/contact', data: data, minify: false);
      expect(html, contains('<form method="post"'));
    });
  });

  group('DVDocumentFormState.forRequest', () {
    test('issues a fresh stamp from the installed protection and reads what the refused post left', () async {
      DVFormProtection.install(DVFormProtection(stamps: DVFormStamps(keys: DVSigningKeys.single('k' * 40))));
      final Response refused = await dvWithRequestSession<Response>(
        post(<String, String>{'name': 'Ada', DVFormPosts.backField: '/contact'}, headers: <String, String>{'sec-fetch-site': 'same-origin'}),
        () => DVFormPosts.answer(
          post(<String, String>{'name': 'Ada', DVFormPosts.backField: '/contact'}),
          <String, String>{'name': 'Ada', DVFormPosts.backField: '/contact', DVFormPosts.stampField: 'old'},
          const Answer(fieldErrors: <String, String>{'email': 'Enter an email address.'}, message: 'Check the fields marked below.'),
        ),
      );
      final String cookie = cookieFrom(refused)!;
      late DVDocumentFormState state;
      await dvWithRequestSession<Response>(page(cookie: cookie), () async {
        state = await DVDocumentFormState.forRequest(path: '/contact');
        return Response(200);
      });
      expect(state.stamp, startsWith('v1.'));
      expect(state.back, '/contact');
      expect(state.values['name'], 'Ada');
      expect(state.values.containsKey(DVFormPosts.stampField), isFalse, reason: 'a spent stamp is never drawn again');
      expect(state.errors.first('email'), 'Enter an email address.');
      expect(state.message, 'Check the fields marked below.');
    });

    test('with no protection installed and no session, it is an empty form with no stamp', () async {
      final DVDocumentFormState state = await DVDocumentFormState.forRequest(path: '/contact');
      expect(state.stamp, isNull);
      expect(state.values, isEmpty);
    });
  });

  group('DVFormPosts', () {
    test('a plain form post is one a server-rendered form sent: form-encoded, carrying where it came from', () {
      expect(DVFormPosts.isFormPost(post(const <String, String>{}), <String, String>{DVFormPosts.backField: '/contact'}), isTrue);
      expect(DVFormPosts.isFormPost(post(const <String, String>{}), <String, String>{'name': 'Ada'}), isFalse);
      expect(
          DVFormPosts.isFormPost(post(const <String, String>{}, type: 'application/json'), <String, String>{DVFormPosts.backField: '/contact'}),
          isFalse);
    });

    test('only a post from this site\'s own page counts: a cross-site one is refused', () {
      expect(DVFormPosts.sameOrigin(post(const <String, String>{}, headers: <String, String>{'sec-fetch-site': 'same-origin'})), isTrue);
      expect(DVFormPosts.sameOrigin(post(const <String, String>{}, headers: <String, String>{'origin': 'http://localhost:8080'})), isTrue);
      expect(DVFormPosts.sameOrigin(post(const <String, String>{}, headers: <String, String>{'sec-fetch-site': 'cross-site', 'origin': 'https://evil.example'})), isFalse);
      expect(DVFormPosts.sameOrigin(post(const <String, String>{}, headers: <String, String>{'origin': 'https://evil.example'})), isFalse);
      expect(DVFormPosts.sameOrigin(post(const <String, String>{})), isFalse, reason: 'no word of where it came from');
    });

    test('an accepted answer goes on to the form\'s next page, 303', () async {
      final Response response = await dvWithRequestSession<Response>(
        post(const <String, String>{}),
        () => DVFormPosts.answer(post(const <String, String>{}),
            <String, String>{DVFormPosts.backField: '/contact', DVFormPosts.nextField: '/contact/sent'}, const Answer(accepted: true, message: 'Thank you.')),
      );
      expect(response.status, 303);
      expect(response.headers.get('location'), '/contact/sent');
      expect(response.headers.get('cache-control'), 'no-store');
    });

    test('a value that is not an answer counts as accepted; with no next page it goes back', () async {
      final Response response = await dvWithRequestSession<Response>(
        post(const <String, String>{}),
        () => DVFormPosts.answer(post(const <String, String>{}), <String, String>{DVFormPosts.backField: '/contact'}, 'sent'),
      );
      expect(response.status, 303);
      expect(response.headers.get('location'), '/contact');
    });

    test('a refusal goes back to the form', () async {
      final Response response = await dvWithRequestSession<Response>(
        post(const <String, String>{}),
        () => DVFormPosts.refused(post(const <String, String>{}), <String, String>{DVFormPosts.backField: '/contact'},
            message: DVFormProtection.retryMessage),
      );
      expect(response.status, 303);
      expect(response.headers.get('location'), '/contact');
    });

    test('never sends the browser off the site: another host or a scheme goes back to the root', () async {
      for (final String back in <String>['//evil.example/x', 'https://evil.example/', 'javascript:alert(1)', '/\\evil.example']) {
        final Response response = await dvWithRequestSession<Response>(
          post(const <String, String>{}),
          () => DVFormPosts.answer(post(const <String, String>{}),
              <String, String>{DVFormPosts.backField: back, DVFormPosts.nextField: back}, const Answer(accepted: true)),
        );
        expect(response.headers.get('location'), '/', reason: back);
      }
    });
  });

  group('DVFormProtection with the proof in the form\'s own fields', () {
    test('a stamp in the posted fields is checked as the header one is', () async {
      DateTime now = DateTime.utc(2026, 12, 29, 12);
      final DVFormProtection protection = DVFormProtection(
          stamps: DVFormStamps(keys: DVSigningKeys.single('k' * 40), clock: () => now));
      final String stamp = protection.stamps.issue();
      now = now.add(const Duration(seconds: 3));
      final Request request = post(const <String, String>{}, headers: <String, String>{'sec-fetch-mode': 'navigate', 'origin': 'http://localhost:8080'});
      expect((await protection.check(request, required: true, anyCaller: true, fields: const <String, String>{})).accepted, isFalse);
      expect((await protection.check(request, required: true, anyCaller: true, fields: <String, String>{DVFormPosts.stampField: stamp})).accepted, isTrue);
      expect((await protection.check(request, required: true, anyCaller: true, fields: <String, String>{DVFormPosts.stampField: stamp})).accepted, isFalse,
          reason: 'spent');
      final String another = protection.stamps.issue();
      now = now.add(const Duration(seconds: 3));
      expect(
          (await protection.check(request,
                  required: true, anyCaller: true, fields: <String, String>{DVFormPosts.stampField: another, DVFormPosts.trapField: 'http://spam'}))
              .accepted,
          isFalse,
          reason: 'the honeypot held something');
    });
  });
}
