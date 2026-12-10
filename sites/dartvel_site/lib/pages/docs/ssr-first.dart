import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'SSR-first rendering',
  description: 'Every page is a real document from the first frame, and Flutter takes over in place.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsSsrFirstPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsssrfirst,
      lead: <String>['Every page is a real document from the first frame, and Flutter takes over in place.'],
      sections: <DocsSection>[
        DocsSection(
          id: 'overview',
          title: 'Overview',
          children: <Widget>[DocsText('Written in the next commit.')],
        ),
      ],
    );
