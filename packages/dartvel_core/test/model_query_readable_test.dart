// A record lacking a field its model cannot do without (stored before the
// field was required, or written around the model) cannot be read back, so
// reads leave it out. Totals have to leave it out too: a list that shows two
// posts must not say three, nor offer a page after the last one, and a page
// of ten must hold ten records when ten readable ones are there.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

class Post {
  const Post(this.id, this.title, this.score);

  final String id;
  final String title;
  final int score;

  static Post fromRecord(DVRecord record) {
    final Map<String, Object?> row = record.values;
    if (row['title'] == null) throw DVIncompleteRecordError('Post', 'title', row['id']);
    return Post(row['id']! as String, row['title']! as String, (row['score'] as num?)?.toInt() ?? 0);
  }
}

class _Engine {
  _Engine(this.name, this.open, {this.close});
  final String name;
  final Future<DVDatabaseAdapter> Function() open;
  final Future<void> Function(DVDatabaseAdapter db)? close;
}

void main() {
  final List<_Engine> engines = <_Engine>[
    _Engine('memory', () async => MemoryDVDatabaseAdapter()),
    _Engine('sqlite', () async => SqliteDVDatabaseAdapter.memory(),
        close: (DVDatabaseAdapter db) async => (db as SqliteDVDatabaseAdapter).close()),
  ];

  for (final _Engine engine in engines) {
    group('a record its model cannot read, on ${engine.name}', () {
      late DVDatabaseAdapter db;
      late DVQuery<Post> posts;

      DVRecordTable table() => DVRecordTable(
            table: 'readable_posts',
            key: 'id',
            columns: const <String>['id', 'title', 'score'],
            types: const <String, String>{'id': 'TEXT', 'title': 'TEXT', 'score': 'BIGINT'},
            database: db,
          );

      setUp(() async {
        db = await engine.open();
        await table().ensureSchema();
        // p0 to p4, with p1 and p3 lacking their title.
        for (int index = 0; index < 5; index++) {
          await table().write(<String, Object?>{
            'id': 'p$index',
            'title': index.isOdd ? null : 'Post $index',
            'score': index,
          });
        }
        posts = DVQuery<Post>(DVQuerySource<Post>(
          table: table,
          load: Post.fromRecord,
          required: const <String>['title'],
        )).orderBy((DVRow<Post> _) => const <DVOrder<Post>>[DVOrder<Post>('id')]);
      });

      tearDown(() async => engine.close?.call(db));

      test('count is the number of records a read shows', () async {
        final List<Post> shown = await posts.all();
        expect(<String>[for (final Post post in shown) post.id], <String>['p0', 'p2', 'p4']);
        expect(await posts.count(), shown.length);
      });

      test('a page is full and its total and last page match what is shown', () async {
        final DVPaginator<Post> first = await posts.paginate(perPage: 2);
        expect(<String>[for (final Post post in first.items) post.id], <String>['p0', 'p2']);
        expect(first.total, 3);
        expect(first.lastPage, 2);
        final DVPaginator<Post> second = await posts.paginate(page: 2, perPage: 2);
        expect(<String>[for (final Post post in second.items) post.id], <String>['p4']);
        expect(second.hasMorePages, isFalse);
      });

      test('a simple page and a cursor page are full and know when nothing follows', () async {
        final DVSimplePage<Post> simple = await posts.simplePaginate(perPage: 3);
        expect(simple.items.length, 3);
        expect(simple.hasMorePages, isFalse);
        final DVCursorPage<Post> cursor = await posts.cursorPaginate(perPage: 3);
        expect(cursor.items.length, 3);
        expect(cursor.next, isNull);
      });

      test('limit and offset count readable records, and sums leave the others out', () async {
        expect(<String>[for (final Post post in await posts.offset(1).limit(1).all()) post.id], <String>['p2']);
        expect(await posts.exists(), isTrue);
        expect(await posts.sum((DVRow<Post> _) => const DVNumberField<Post, int>('score')), 0 + 2 + 4);
      });
    });
  }
}
