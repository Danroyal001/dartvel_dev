// What modules add under a record's server-rendered document: the comments
// module adds a thread's approved comments under a blog post, without the
// blog knowing the comments module exists.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  late DVModuleRegistry registry;

  setUp(() async {
    registry = DVModuleRegistry();
    registry.register(id: 'comments', mountPath: '/', config: const <String, Object?>{'deployment': 'embedded', 'version': '1'});
    await registry.boot(DVMemoryModuleStateStore());
    registry('comments').contribute(
      dvRecordDocuments,
      DVRecordDocument((String thread) async => <DVDocumentBlock>[
            DVDocumentBlock.heading('Comments on $thread'),
          ]),
    );
  });

  test("a module's blocks are added for the record it is asked about", () async {
    final List<DVDocumentBlock> blocks = await dvRecordDocumentBlocks('blog/posts/rain', registry: registry);
    expect(blocks.single.text, 'Comments on blog/posts/rain');
  });

  test('a module switched off adds nothing', () async {
    await registry.disable('comments');
    expect(await dvRecordDocumentBlocks('blog/posts/rain', registry: registry), isEmpty);
  });

  test("one module failing never fails the page: its blocks are left out", () async {
    registry.contribute(dvRecordDocuments, DVRecordDocument((String thread) async => throw StateError('down')));
    final List<DVDocumentBlock> blocks = await dvRecordDocumentBlocks('t', registry: registry);
    expect(blocks.single.text, 'Comments on t');
  });
}
