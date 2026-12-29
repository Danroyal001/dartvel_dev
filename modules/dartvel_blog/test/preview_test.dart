// A reviewer previews a post on its own page before it is live: the draft
// has a publish time in the future, or `published` off, and the
// page still shows it -- that one post, for that one request, and no other.
import 'package:dartvel_blog/src/store.dart';
import 'package:dartvel_core/dartvel.dart' show DVDatabase, MemoryDVDatabaseAdapter;
import 'package:dartvel_core/framework.dart' show DVRecordPreview;
import 'package:test/test.dart';

DVRecordPreview draft(Map<String, Object?> values) => DVRecordPreview(
      table: 'blogposts',
      key: 'p1',
      values: <String, Object?>{
        'id': 'p1',
        'slug': 'hello-workflow',
        'title': 'Hello workflow',
        'summary': '',
        'body': 'Draft body.',
        'category': '',
        'tags': '',
        'author': '',
        ...values,
      },
      lifetime: const Duration(hours: 1),
    );

void main() {
  setUp(() => const DVDatabase().configure(MemoryDVDatabaseAdapter()));

  test('a draft not switched on is shown while it is previewed',
      () async {
    final preview = draft(<String, Object?>{'publishAt': '2026-01-01T00:00:00.000Z', 'published': 0});
    final shown = await DVRecordPreview.run(preview, () => blogLivePost('hello-workflow'));
    expect(shown?.title, 'Hello workflow');
  });

  test('a draft scheduled for tomorrow is shown while it is previewed', () async {
    final preview = draft(<String, Object?>{
      'publishAt': DateTime.now().toUtc().add(const Duration(days: 1)).toIso8601String(),
      'published': 1,
    });
    final shown = await DVRecordPreview.run(preview, () => blogLivePost('hello-workflow'));
    expect(shown?.title, 'Hello workflow');
  });

  test('without the preview, and at another slug, it is not there', () async {
    final preview = draft(<String, Object?>{'publishAt': '2026-01-01T00:00:00.000Z', 'published': 0});
    expect(await blogLivePost('hello-workflow'), isNull);
    expect(await DVRecordPreview.run(preview, () => blogLivePost('another-post')), isNull);
  });
}
