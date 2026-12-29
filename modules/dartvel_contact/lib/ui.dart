/// The contact module's client-only contributions (`dartvel.module.ui`).
library;

import 'dartvel_client/dartvel_client.dart';

/// Adds "Contact" to the application's menu while the module is on.
void contributeContact(DVModule module) {
  module.contribute(
    DVModuleSlots.navigation,
    DVModuleLink(label: 'Contact', target: DVRouteTarget(module.resolve(DVRoutes.index.path))),
    order: 90,
  );
}
