/// Comments under any record of a Dartvel app. The server and the client
/// both load this library, so it imports no Flutter.
library;

import 'package:dartvel_core/dartvel.dart';

import 'src/document.dart';
import 'src/store.dart';

export 'src/rules.dart';
export 'src/views.dart';

/// `dartvel.module.start`, in the client and the server: adds a thread's
/// approved comments under the server-rendered document of any page that
/// asks for its record's blocks (`dvRecordDocumentBlocks`). Only a server
/// asks, so the client never reads the store.
void startComments(DVModule module) {
  module.contribute(
    dvRecordDocuments,
    DVRecordDocument((String record) async => commentsDocument(await commentsShown(record))),
  );
}
