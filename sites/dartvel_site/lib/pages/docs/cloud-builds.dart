import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Build on Dartvel Cloud',
  description: 'Build for a target whose toolchain is not on your machine.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsCloudBuildsPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docscloudbuilds,
      lead: <String>['Build for a target whose toolchain is not on your machine.'],
      sections: <DocsSection>[
        DocsSection(
          id: 'overview',
          title: 'Overview',
          children: <Widget>[DocsText('Written in the next commit.')],
        ),
      ],
    );
