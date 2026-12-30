// docs:start routing-layout
// lib/pages/_layout.dart wraps every page in lib/pages.
import 'package:flutter/widgets.dart';

import '../dartvel_client/dartvel_client.dart';

class const Layout({super.key, required super.child}) extends DartvelLayout {
  @override
  Widget build(BuildContext context) => DVBox.list(<Widget>[
        DVBox.row(<Widget>[
          DVNavLink(to: DVRoutes.index, child: const DVText('Home')),
          DVNavLink(to: DVRoutes.about, child: const DVText('About')),
        ], spacing: 16),
        Expanded(child: child),
        // © <year> <holder>, linking where dartvel.copyright says.
        DVCopyrightLink(
          holder: DartvelConfig.copyrightHolder,
          url: DartvelConfig.copyrightUrl,
          label: DartvelConfig.copyrightLabel,
        ),
      ]);
}
// docs:end
