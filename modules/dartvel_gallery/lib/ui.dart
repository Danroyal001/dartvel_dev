/// The gallery's client-only contributions (`dartvel.module.ui`).
library;

import 'dartvel_client/dartvel_client.dart';

/// Adds the gallery to the application's menu while the module is on.
void contributeGallery(DVModule module) {
  final String title = module.settings.get<String>('title') ?? '';
  module.contribute(
    DVModuleSlots.navigation,
    DVModuleLink(
      label: title.isEmpty ? 'Gallery' : title,
      target: DVRouteTarget(module.resolve(DVRoutes.index.path)),
    ),
    order: 45,
  );
}
