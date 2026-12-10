import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Over-the-air updates for Dartvel apps',
  description: 'Ship a Dart fix to installed apps without a store release.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsUpdatesPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsupdates,
      lead: <String>['Ship a Dart fix to installed apps without a store release.'],
      sections: <DocsSection>[
        DocsSection(
          id: 'overview',
          title: 'Overview',
          children: <Widget>[DocsText('Written in the next commit.')],
        ),
      ],
    );
