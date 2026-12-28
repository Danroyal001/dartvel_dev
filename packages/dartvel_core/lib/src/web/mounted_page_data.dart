/// A mounted module's request-time page data, in its parent's server.
///
/// A module is a whole Dartvel project, so it writes its
/// `lib/backend/page_data/index.dart` against its own addresses (`/`,
/// `/posts/:slug`) and knows nothing about where it is mounted. The parent's
/// generated server hands each module's resolvers to [dvMountedPageData] with
/// the mount it gave it, and serves them beside its own.
library;

import '../modules/modules.dart' show dvModuleRegistry;
import 'page_data.dart';

/// [routes], a module's own `dartvelRoutePageData`, with every pattern under
/// [mount]. While module [id] is switched off its pages answer as pages that
/// are not there (hidden: a 404 with none of the data), as the client hides
/// them. [enabled] decides that; by default the running registry does.
Map<String, DVPageDataResolver> dvMountedPageData(
  String id,
  String mount,
  Map<String, DVPageDataResolver> routes, {
  bool Function(String id)? enabled,
}) {
  final bool Function(String id) isOn =
      enabled ?? (String id) => dvModuleRegistry.maybeGet(id)?.enabled ?? true;
  final String base = mount == '/' ? '' : mount.replaceAll(RegExp(r'/+$'), '');
  String under(String pattern) {
    if (base.isEmpty) return pattern;
    return pattern == '/' ? base : '$base$pattern';
  }

  return <String, DVPageDataResolver>{
    for (final MapEntry<String, DVPageDataResolver> entry in routes.entries)
      under(entry.key): (DVPageRequest request) {
        if (!isOn(id)) return DVPageData(title: id, visibility: DVPageVisibility.hidden);
        return entry.value(request);
      },
  };
}
