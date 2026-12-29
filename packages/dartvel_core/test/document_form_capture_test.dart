// A server-rendered form in the page the build captured.
//
// SSR-first serves the captured page, laid out in the app's own look, from
// the first paint until Flutter takes over in place. A page whose data holds
// a form (DVDocumentBlock.form) must keep that: the captured page is served,
// and the fields it already draws are made a working form for this request
// -- named after the function's parameters, carrying a fresh stamp, what was
// typed and each problem -- so the first frame is the app's and a browser
// with scripting off can still send. Only when the capture does not draw the
// form is the data's own document served instead.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

const String _shell = '<!DOCTYPE html><html><head><title>App</title></head><body><div id="app"></div></body></html>';

final String ssrShell = _shell.replaceFirst(
  '</head>',
  '${dvSsrFirstHead(background: '#ffffff', darkBackground: '#000000', accent: '#b83a12')}</head>',
);

const DVDocumentForm contactForm = DVDocumentForm(
  action: '/contact/send',
  next: '/contact/sent',
  submit: 'Send message',
  fields: <DVDocumentField>[
    DVDocumentField('name', 'Your name', required: true, autocomplete: 'name'),
    DVDocumentField('email', 'Your email', type: 'email', required: true, autocomplete: 'email'),
    DVDocumentField('subject', 'Subject (optional)'),
    DVDocumentField('message', 'Message', type: 'textarea', required: true),
  ],
);

const DVPageData contactData = DVPageData(title: 'Contact', document: <DVDocumentBlock>[DVDocumentBlock.form(contactForm)]);

// The contact page as a site build captured and laid it out (trimmed): the
// app's header link, its heading, the four fields, the honeypot and the
// button, each with the id the layout styles it by.
const String captured = '<div class="dvl"><div class="dvp" aria-hidden="true"><i id="dvp14"></i></div>'
    '<a id="dva1" href="/blog/" title="Blog" aria-label="Blog"><span id="dvr8">Blog</span></a>\n'
    '<h1><span id="dvr12">Get in touch</span></h1>\n'
    '<p><label for="dv-field-1"><span class="dvu">Your name</span></label> <input placeholder="Your name" id="dv-field-1" type="text" name="Your name" data-dv-field="Your name"></p>\n'
    '<p class="dv-trap" aria-hidden="true"><label for="dv-trap"><span class="dvu">Leave this field empty</span></label> <input id="dv-trap" type="text" name="dv-trap" data-dv-field="Leave this field empty" tabindex="-1" autocomplete="off" spellcheck="false"></p>\n'
    '<p><label for="dv-field-2"><span class="dvu">Your email</span></label> <input placeholder="Your email" id="dv-field-2" type="text" name="Your email" data-dv-field="Your email" autocomplete="email" inputmode="email"></p>\n'
    '<p><label for="dv-field-3"><span class="dvu">Subject (optional)</span></label> <input placeholder="Subject (optional)" id="dv-field-3" type="text" name="Subject (optional)" data-dv-field="Subject (optional)"></p>\n'
    '<p><label for="dv-field-4"><span class="dvu">Message</span></label> <textarea placeholder="Message" id="dv-field-4" name="Message" data-dv-field="Message"></textarea></p>\n'
    '<p><strong id="dva5" tabindex="0" role="button" title="Send message" aria-label="Send message"><span id="dvr13">Send message</span></strong></p>'
    '<i id="dv-first-screen" aria-hidden="true" hidden></i></div>';

const DVRoutePage route = DVRoutePage(route: '/contact', title: 'Contact', html: captured);

String render(DVDocumentFormState state, {DVRoutePage page = route, DVPageData data = contactData}) =>
    dvRenderWithDocumentForm(state, () => dvRenderPage(shell: ssrShell, path: '/contact', data: data, route: page, minify: false));

/// The start tag of the element whose id is [id].
String tagOf(String html, String id) => RegExp('<[a-z]+\\b[^>]*\\bid="$id"[^>]*>').firstMatch(html)!.group(0)!;

void main() {
  group('a form the capture draws', () {
    test('is served as the laid-out capture, the app\'s first frame, not the data\'s own document', () {
      final String html = render(DVDocumentFormState(stamp: 'v1.k.1.n.s', back: '/contact'));
      expect(html, contains('class="dvl"'));
      expect(html, contains('<span id="dvr8">Blog</span>'), reason: 'the app\'s header is in the first frame');
      expect(html, isNot(contains('id="dv-form-name"')), reason: 'not the data\'s plain document');
    });

    test('becomes a working form: posts to the function, each field named after its parameter', () {
      final String html = render(DVDocumentFormState(stamp: 'v1.k.1.n.s', back: '/contact'));
      expect(html, contains('<form id="dv-form" method="post" action="/api/contact/send" class="dv-form">'));
      final String name = tagOf(html, 'dv-field-1');
      expect(name, contains(' name="name"'));
      expect(name, contains(' form="dv-form"'));
      expect(name, contains('data-dv-field="Your name"'), reason: 'the app still takes over what was typed');
      expect(name, contains('aria-required="true"'));
      expect(tagOf(html, 'dv-field-2'), contains(' name="email"'));
      expect(tagOf(html, 'dv-field-3'), contains(' name="subject"'));
      expect(tagOf(html, 'dv-field-3'), isNot(contains('aria-required')));
      expect(tagOf(html, 'dv-field-4'), allOf(startsWith('<textarea'), contains(' name="message"'), contains(' form="dv-form"')));
      expect(tagOf(html, 'dv-trap'), contains(' form="dv-form"'), reason: 'the honeypot goes with the post');
      expect(html, isNot(contains('name="Your name"')));
    });

    test('carries this request\'s stamp, where it came from and where an accepted send goes', () {
      final String html = render(DVDocumentFormState(stamp: 'v1.k.1.n.s', back: '/contact'));
      final String form = html.substring(html.indexOf('<form id="dv-form"'), html.indexOf('</form>'));
      expect(form, contains('<input type="hidden" name="_dv_stamp" value="v1.k.1.n.s">'));
      expect(form, contains('<input type="hidden" name="_dv_back" value="/contact">'));
      expect(form, contains('<input type="hidden" name="_dv_next" value="/contact/sent">'));
    });

    test('its button is a real submit button, still the box the layout places', () {
      final String html = render(DVDocumentFormState(stamp: 'v1.k.1.n.s', back: '/contact'));
      final String button = tagOf(html, 'dva5');
      expect(button, startsWith('<button type="submit" form="dv-form"'));
      expect(button, contains('class="dv-form-submit"'));
      expect(button, contains('aria-label="Send message"'));
      expect(button, isNot(contains('role="button"')));
      expect(html, contains('<span id="dvr13">Send message</span></button>'));
      expect(html, isNot(contains('<strong id="dva5"')));
    });

    test('while laid out, the button draws nothing of its own over the app\'s painted one', () {
      final String html = render(DVDocumentFormState(stamp: 'v1.k.1.n.s', back: '/contact'));
      expect(
        html,
        contains('@media screen and (scripting:enabled){html:not([data-dv-app]):not([data-dv-plain]) .dvl .dv-form-submit{'),
        reason: 'gated as the layout is: with scripting off it stays a visible button in the reading column',
      );
    });

    test('after a refused post: what was typed is kept and each problem is next to its field', () {
      final String html = render(DVDocumentFormState(
        stamp: 'v1.k.1.n.s',
        back: '/contact',
        values: <String, String>{'name': 'Ada "Countess" <Lovelace>', 'message': 'Hi <there> & bye'},
        errors: DVErrorBag(<String, List<String>>{
          'email': <String>['Enter an email address like name@example.com.'],
        }),
        message: 'Check the fields marked below.',
      ));
      expect(tagOf(html, 'dv-field-1'), contains(' value="Ada &quot;Countess&quot; &lt;Lovelace&gt;"'));
      expect(html, contains('>Hi &lt;there&gt; &amp; bye</textarea>'));
      final String email = tagOf(html, 'dv-field-2');
      expect(email, contains('aria-invalid="true"'));
      expect(email, contains('aria-describedby="dv-field-2-error"'));
      expect(html, contains('<span id="dv-field-2-error" class="dv-form-error dvu">Enter an email address like name@example.com.</span>'));
      expect(tagOf(html, 'dv-field-1'), isNot(contains('aria-invalid')));
      expect(html, contains('<p role="alert" class="dv-form-message dvu">Check the fields marked below.</p>'));
      expect(html.indexOf('dv-form-message'), lessThan(html.indexOf('id="dv-field-1"')), reason: 'the summary comes before the fields');
    });

    test('a capture with no honeypot gets one, inside the form', () {
      final String noTrap = captured.replaceFirst(RegExp(r'<p class="dv-trap"[\s\S]*?</p>\n'), '');
      final String html = render(DVDocumentFormState(stamp: 'v1.k.1.n.s', back: '/contact'),
          page: const DVRoutePage(route: '/contact', title: 'Contact').copyWithHtml(noTrap));
      final String form = html.substring(html.indexOf('<form id="dv-form"'), html.indexOf('</form>'));
      expect(form, contains('name="dv-trap"'));
    });
  });

  group('a capture that does not draw the form', () {
    test('missing one of its fields: the data\'s own document is served', () {
      final String without = captured.replaceFirst(RegExp(r'<p><label for="dv-field-4">[\s\S]*?</p>\n'), '');
      final String html = render(DVDocumentFormState(stamp: 'v1.k.1.n.s', back: '/contact'),
          page: const DVRoutePage(route: '/contact', title: 'Contact').copyWithHtml(without));
      expect(html, isNot(contains('class="dvl"')));
      expect(html, contains('<form method="post" action="/api/contact/send" class="dv-form">'));
    });

    test('with a button that is not the form\'s submit: the data\'s own document is served', () {
      final String other = captured.replaceAll('Send message', 'Post');
      final String html = render(DVDocumentFormState(stamp: 'v1.k.1.n.s', back: '/contact'),
          page: const DVRoutePage(route: '/contact', title: 'Contact').copyWithHtml(other));
      expect(html, isNot(contains('class="dvl"')));
      expect(html, contains('<button type="submit">Send message</button>'));
    });
  });

  test('a link the capture writes with a trailing slash is the same address', () {
    // A module's index resolves under its mount as `/contact/`; the page
    // data names the mount, `/contact`. Same page, so the capture says it.
    const DVRoutePage sentRoute = DVRoutePage(
      route: '/contact/sent',
      title: 'Message sent',
      html: '<div class="dvl"><h1><span id="dvr1">Thank you. Your message has been sent.</span></h1>\n'
          '<a id="dva1" href="/contact/" title="Send another message" aria-label="Send another message"><span id="dvr2">Send another message</span></a></div>',
    );
    const DVPageData sent = DVPageData(title: 'Thank you. Your message has been sent.', document: <DVDocumentBlock>[
      DVDocumentBlock.link('Send another message', '/contact'),
    ]);
    final String html = dvRenderPage(shell: ssrShell, path: '/contact/sent', data: sent, route: sentRoute, minify: false);
    expect(html, contains('class="dvl"'));
  });
}

extension on DVRoutePage {
  DVRoutePage copyWithHtml(String html) => DVRoutePage(route: this.route, title: title, html: html);
}
