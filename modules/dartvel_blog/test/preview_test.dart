// A reviewer previews a post on its own page before it is live: the draft
// has a publish time in the future, or `published` off, and the
// page still shows it -- that one post, for that one request, and no other.
import 'package:dartvel_blog/src/store.dart';
import 'package:dartvel_core/dartvel.dart' show DVDatabase, MemoryDVDatabaseAdapter;
import 'package:dartvel_core/framework.dart' show DVRecordPreview, DVRecordTable;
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

  // A record lacking a field the model cannot do without -- stored before
  // Studio asked for it, or written around it -- cannot be read back as a
  // BlogPost. Its page answers as a missing post does, never with an error,
  // and every other post still shows.
  group('a post lacking a field it cannot do without', () {
    test('previewed with no publish time, its page is not found rather than '
        'failing', () async {
      final preview = draft(<String, Object?>{'publishAt': null, 'published': 0});
      expect(await DVRecordPreview.run(preview, () => blogLivePost('hello-workflow')),
          isNull);
    });

    test('stored live with no title, it is left out of its page and the list',
        () async {
      final DVRecordTable posts = DVRecordTable(
        table: 'blogposts',
        key: 'id',
        columns: const <String>[
          'id', 'slug', 'title', 'publishAt', 'summary', 'body', 'cover',
          'category', 'tags', 'author', 'published',
        ],
      );
      await posts.ensureSchema();
      Map<String, Object?> post(String id, {String? title}) => <String, Object?>{
            'id': id,
            'slug': id,
            'title': title,
            'publishAt': '2026-01-01T00:00:00.000Z',
            'summary': '',
            'body': '',
            'category': '',
            'tags': '',
            'author': '',
            'published': 1,
          };
      await posts.write(post('broken'));
      await posts.write(post('fine', title: 'Fine'));

      expect(await blogLivePost('broken'), isNull);
      expect((await blogLivePost('fine'))?.title, 'Fine');
      final listing = await blogListingFor();
      expect(<String>[for (final post in listing.posts) post.slug], <String>['fine']);
    });

    test('it is not counted: a full first page, and no page after the last', () async {
      final DVRecordTable posts = DVRecordTable(
        table: 'blogposts',
        key: 'id',
        columns: const <String>[
          'id', 'slug', 'title', 'publishAt', 'summary', 'body', 'cover',
          'category', 'tags', 'author', 'published',
        ],
      );
      await posts.ensureSchema();
      Map<String, Object?> post(String id, String publishAt, {String? title}) => <String, Object?>{
            'id': id, 'slug': id, 'title': title, 'publishAt': publishAt,
            'summary': '', 'body': '', 'category': '', 'tags': '', 'author': '',
            'published': 1,
          };
      // A page's worth of posts that show (ten), and the newest lacking its title.
      for (int day = 1; day <= 10; day++) {
        await posts.write(post('post-$day', '2026-01-${day.toString().padLeft(2, '0')}T00:00:00.000Z', title: 'Post $day'));
      }
      await posts.write(post('broken', '2026-02-01T00:00:00.000Z'));

      final listing = await blogListingFor();
      expect(listing.posts, hasLength(10));
      expect(listing.pages, 1, reason: 'no "Older posts" link to an empty page');
    });
  });
}
