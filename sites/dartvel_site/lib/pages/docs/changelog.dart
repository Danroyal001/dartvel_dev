import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel changelog',
  description: 'What changed in each release, newest first.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsChangelogPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docschangelog,
      lead: <String>['What changed in each release, newest first.'],
      sections: <DocsSection>[
        DocsSection(
          id: 'overview',
          title: 'Overview',
          children: <Widget>[DocsText('Written in the next commit.')],
        ),
      ],
    );
