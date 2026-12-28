/// The blog's client-only contributions (`dartvel.module.ui`).
library;


import 'dartvel_client/dartvel_client.dart';

/// Adds "Blog" to the application's menu while the module is on.
void contributeBlog(DVModule module) {
  module.contribute(
    DVModuleSlots.navigation,
    DVModuleLink(
      label: module.settings.get<String>('title') ?? 'Blog',
      target: DVRouteTarget(module.resolve(DVRoutes.index.path)),
    ),
    order: 40,
  );
}
