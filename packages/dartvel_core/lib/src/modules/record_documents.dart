/// What modules add under a record's server-rendered document.
///
/// A page about one record (a blog post, a product) asks
/// [dvRecordDocumentBlocks] with the record's key and appends what comes
/// back. A module that has something to say about any record -- the comments
/// module's approved comments -- contributes a [DVRecordDocument] in its
/// start function, which runs on the server. Neither knows the other exists.
library;

import '../observability/logging.dart' show DVLogLevel;
import '../observability/observability.dart';
import '../web/page_data.dart' show DVDocumentBlock;
import 'module_state.dart' show DVModuleSlot;
import 'modules.dart' show DVModuleRegistry, dvModuleRegistry;

/// A module's blocks for the record named by its key (`blog/posts/rain`).
class DVRecordDocument {
  const DVRecordDocument(this.blocks);

  final Future<List<DVDocumentBlock>> Function(String record) blocks;
}

/// The slot record documents are contributed to.
const DVModuleSlot<DVRecordDocument> dvRecordDocuments = DVModuleSlot<DVRecordDocument>('app.recordDocuments');

/// Every enabled module's blocks for [record], in contribution order. A
/// module that throws is left out and logged: what a module adds never
/// fails the page it is added to.
Future<List<DVDocumentBlock>> dvRecordDocumentBlocks(String record, {DVModuleRegistry? registry}) async {
  final List<DVDocumentBlock> blocks = <DVDocumentBlock>[];
  for (final DVRecordDocument document in (registry ?? dvModuleRegistry).contributions(dvRecordDocuments)) {
    try {
      blocks.addAll(await document.blocks(record));
    } catch (error) {
      DVObservability.log('a module\'s document for $record failed', level: DVLogLevel.warn, tag: 'modules', error: error);
    }
  }
  return blocks;
}
