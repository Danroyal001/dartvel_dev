// The contact pages' server-rendered documents. The form is a real form
// posting to contactSend (DVDocumentBlock.form), so it sends with scripting
// off: the server draws it with this request's form stamp, and after a
// refused post with what was typed and each problem next to its field. An
// accepted send goes on to the thank-you page, at its own address.
import 'package:dartvel_core/dartvel.dart';

import '../../src/inbox.dart';

/// Where the module is mounted, from the pattern [request] matched for the
/// module's own path [own] (`/contact/sent` for `/sent` is `/contact`).
String _mount(DVPageRequest request, String own) {
  final String pattern = request.pattern;
  if (own == '/') return pattern;
  if (!pattern.endsWith(own)) return '/';
  final String mount = pattern.substring(0, pattern.length - own.length);
  return mount.isEmpty ? '/' : mount;
}

String _under(String mount, String own) => mount == '/' ? own : (own == '/' ? mount : '$mount$own');

/// The form's fields: each is a parameter of contactSend.
const List<DVDocumentField> contactFields = <DVDocumentField>[
  DVDocumentField('name', 'Your name', required: true, autocomplete: 'name'),
  DVDocumentField('email', 'Your email', type: 'email', required: true, autocomplete: 'email'),
  DVDocumentField('subject', 'Subject (optional)'),
  DVDocumentField('message', 'Message', type: 'textarea', required: true),
];

final Map<String, DVPageDataResolver> dartvelRoutePageData = <String, DVPageDataResolver>{
  '/': (DVPageRequest request) {
    final String heading = contactSetting('heading', 'Get in touch');
    final String intro = contactSetting('intro', '');
    return DVPageData(
      title: heading,
      description: intro.isEmpty ? null : intro,
      document: <DVDocumentBlock>[
        if (intro.isNotEmpty) DVDocumentBlock.paragraph(intro),
        DVDocumentBlock.form(DVDocumentForm(
          action: '/contact/send',
          fields: contactFields,
          submit: 'Send message',
          next: _under(_mount(request, '/'), '/sent'),
        )),
      ],
    );
  },
  '/sent': (DVPageRequest request) => DVPageData(
        title: contactSetting('successMessage', 'Thank you. Your message has been sent.'),
        document: <DVDocumentBlock>[
          DVDocumentBlock.link('Send another message', _under(_mount(request, '/sent'), '/')),
        ],
      ),
};
