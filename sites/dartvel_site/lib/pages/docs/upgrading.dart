import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Upgrading Dartvel and its version numbers',
  description: 'Move a project to a new release, and read what the version number means.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsUpgradingPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsupgrading,
      lead: <String>['Move a project to a new release, and read what the version number means.'],
      sections: <DocsSection>[
        DocsSection(
          id: 'overview',
          title: 'Overview',
          children: <Widget>[DocsText('Written in the next commit.')],
        ),
      ],
    );
