import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Analytics and consent',
  description: 'Count visits and clicks on your own server, with the visitor consent.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsAnalyticsPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsanalytics,
      lead: <String>['Count visits and clicks on your own server, with the visitor consent.'],
      sections: <DocsSection>[
        DocsSection(
          id: 'overview',
          title: 'Overview',
          children: <Widget>[DocsText('Written in the next commit.')],
        ),
      ],
    );
