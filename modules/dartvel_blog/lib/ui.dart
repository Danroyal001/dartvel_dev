/// The blog's client-only contributions (`dartvel.module.ui`).
library;

import 'dartvel_client/dartvel_client.dart';

/// What the blog is about, from its settings, for a menu with room for a line.
String _about(DVModule module) {
  final String? about = module.settings.get<String>('description');
  return about == null || about.trim().isEmpty ? 'Every post, newest first.' : about.trim();
}

/// Adds "Blog" to the application's menu while the module is on.
void contributeBlog(DVModule module) {
  module.contribute(
    DVModuleSlots.navigation,
    DVModuleLink(
      label: module.settings.get<String>('title') ?? 'Blog',
      target: DVRouteTarget(module.resolve(DVRoutes.index.path)),
      description: _about(module),
    ),
    order: 40,
  );
}
