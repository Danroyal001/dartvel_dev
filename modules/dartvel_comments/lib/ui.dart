/// The comments module's client-only contributions (`dartvel.module.ui`).
library;

import 'dartvel_client/dartvel_client.dart';

/// Puts the comments under every record page that lists the modules'
/// record sections (`DVRecordSections`), such as a blog post.
void contributeComments(DVModule module) {
  module.contribute(
    DVModuleSlots.recordSections,
    DVModuleRecordSection(title: 'Comments', builder: (context, String record) => CommentsSection(thread: record)),
    order: 50,
  );
}
