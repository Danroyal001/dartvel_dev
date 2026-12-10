import 'package:material_ui/material_ui.dart';

import '../../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Dartvel Studio guide',
  description: 'Open Studio, grant access, and see what each screen does and does not do.',
  showAppBar: false,
)
@pragma('vm:entry-point')
Widget _docsStudioPage(BuildContext context) => const DocsArticle(
      page: DVRoutes.docsstudio,
      lead: <String>['Open Studio, grant access, and see what each screen does and does not do.'],
      sections: <DocsSection>[
        DocsSection(
          id: 'overview',
          title: 'Overview',
          children: <Widget>[DocsText('Written in the next commit.')],
        ),
      ],
    );
