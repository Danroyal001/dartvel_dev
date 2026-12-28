// The contact page's server-rendered document: the title (the shell writes
// it as the page's one level-1 heading), the intro and the fields' labels,
// the words a reader sees before the app takes over.
import 'package:dartvel_core/dartvel.dart';

import '../../src/inbox.dart';

final Map<String, DVPageDataResolver> dartvelRoutePageData = <String, DVPageDataResolver>{
  '/': (DVPageRequest request) {
    final String heading = contactSetting('heading', 'Get in touch');
    final String intro = contactSetting('intro', '');
    return DVPageData(
      title: heading,
      description: intro.isEmpty ? null : intro,
      document: <DVDocumentBlock>[
        if (intro.isNotEmpty) DVDocumentBlock.paragraph(intro),
        const DVDocumentBlock.paragraph('Your name'),
        const DVDocumentBlock.paragraph('Your email'),
        const DVDocumentBlock.paragraph('Subject (optional)'),
        const DVDocumentBlock.paragraph('Message'),
        const DVDocumentBlock.paragraph('Send message'),
      ],
    );
  },
};
