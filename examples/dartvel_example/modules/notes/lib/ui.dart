/// The notes module's client-only contributions (`dartvel.module.ui`).
library;

import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/widgets.dart';

import 'dartvel_client/dartvel_client.dart';

/// Adds the module's page to the application's menu. The link is listed
/// while the module is switched on and disappears while it is off.
void contributeNotes(DVModule module) {
  module.contribute(
    DVModuleSlots.navigation,
    DVModuleLink(
      label: 'Notes',
      // The module's own typed route, under wherever it was mounted.
      target: DVRouteTarget(module.resolve(DVRoutes.index.path)),
      icon: const IconData(0xe873, fontFamily: 'MaterialIcons'),
    ),
    order: 50,
  );
}
