// A data model's generated admin as a table a person works through: search,
// filter and sort asked of the database, numbered pages, columns hidden and
// remembered, and actions on every record ticked -- each one asked of the
// model's policy as a single edit is.
//
// The admin listed one label per record with Previous and Next: no search,
// no sort, no filter, no way to act on more than one record at a time.
import 'package:dartvel_core/framework.dart' show DVQuerySource, DVRecord, DVRecordTable;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class Post {
  const Post({required this.id, required this.title, required this.published});

  final String id;
  final String title;
  final bool published;

  Post copyWith({String? title, bool? published}) => Post(
        id: id,
        title: title ?? this.title,
        published: published ?? this.published,
      );

  Map<String, Object?> toRow() => <String, Object?>{
        'id': id,
        'title': title,
        'published': published ? 1 : 0,
      };

  static Post fromRow(Map<String, Object?> row) => Post(
        id: '${row['id']}',
        title: '${row['title']}',
        published: '${row['published']}' == '1' || row['published'] == true,
      );
}

/// What the generator writes for a model: its typed fields.
extension on DVRow<Post> {
  DVTextField<Post> get id => const DVTextField<Post>('id');
  DVTextField<Post> get title => const DVTextField<Post>('title');
  DVBoolField<Post> get published => const DVBoolField<Post>('published');
}

/// The columns the generator writes for [Post].
final List<DVAdminColumn<Post>> _columns = <DVAdminColumn<Post>>[
  DVAdminColumn<Post>(
    name: 'id',
    label: 'Id',
    cell: (Post model) => model.id,
    order: (DVRow<Post> row, bool descending) =>
        descending ? row.id.desc : row.id.asc,
    match: (DVRow<Post> row, String text) => row.id.contains(text),
    where: (DVRow<Post> row, String value) => row.id.equals(value),
  ),
  DVAdminColumn<Post>(
    name: 'title',
    label: 'Title',
    cell: (Post model) => model.title,
    order: (DVRow<Post> row, bool descending) =>
        descending ? row.title.desc : row.title.asc,
    match: (DVRow<Post> row, String text) => row.title.contains(text),
    where: (DVRow<Post> row, String value) => row.title.equals(value),
  ),
  DVAdminColumn<Post>(
    name: 'published',
    label: 'Published',
    cell: (Post model) => '${model.published}',
    order: (DVRow<Post> row, bool descending) =>
        descending ? row.published.desc : row.published.asc,
    values: const <String>['true', 'false'],
    where: (DVRow<Post> row, String value) =>
        row.published.equals(value == 'true'),
    set: (Post model, String value) =>
        model.copyWith(published: value == 'true'),
  ),
];

Finder _key(String key) => find.byKey(ValueKey<String>(key));

void main() {
  late SqliteDVDatabaseAdapter database;
  late DVRecordTable posts;
  late DVQuery<Post> query;
  late DVMemoryDataTablePreferences preferences;
  late List<String> refusedUpdates;

  Future<Post> save(Post post) async {
    final DVRecord? current = await posts.read(post.id);
    await posts.write(post.toRow(), base: current);
    return post;
  }

  Future<Post?> stored(String id) async {
    final DVRecord? record = await posts.read(id);
    return record == null ? null : Post.fromRow(record.values);
  }

  setUp(() async {
    database = SqliteDVDatabaseAdapter.memory();
    DV.Database.configure(database);
    posts = DVRecordTable(
      table: 'posts',
      key: 'id',
      columns: const <String>['id', 'title', 'published'],
      database: database,
    );
    await posts.ensureSchema();
    for (int i = 1; i <= 60; i++) {
      await posts.write(Post(
        id: 'post-${i.toString().padLeft(2, '0')}',
        title: i == 7 ? 'Hello world' : 'Post $i',
        published: i.isEven,
      ).toRow());
    }
    query = DVQuery<Post>(DVQuerySource<Post>(
      table: () => posts,
      load: (DVRecord record) => Post.fromRow(record.values),
    ));
    preferences = DVMemoryDataTablePreferences();
    refusedUpdates = <String>[];
    registerDVModelFactory<Post>(
        () => const Post(id: '', title: '', published: false));
    DV.Test.resetPolicies();
    DV.Auth.authorization.register<Object?, Post>(
        'create', (Object? user, Post post) => true);
    DV.Auth.authorization.register<Object?, Post>(
        'delete', (Object? user, Post post) => true);
    // One record nobody may change: a bulk action has to ask about each.
    DV.Auth.authorization.register<Object?, Post>(
        'update', (Object? user, Post post) => !refusedUpdates.contains(post.id));
  });

  tearDown(() {
    DV.Test.resetPolicies();
    DV.Test.resetAuth();
    database.close();
    dvModelFactories.clear();
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Material(
        child: DVModelAdmin<Post>(
          title: 'Post',
          query: query,
          columns: _columns,
          preferences: preferences,
          loadPage: (int page, int perPage) =>
              query.paginate(page: page, perPage: perPage),
          save: save,
          destroy: (Post post) async {
            await posts.delete(post.id, base: await posts.read(post.id));
          },
          blank: () => const Post(id: 'new', title: '', published: false),
          label: (Post post) => post.id,
          form: (Post model, void Function(Post) onSubmit) =>
              DVForm<Post>(model, onSubmit),
        ),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  testWidgets('a numbered page at a time, read from the database',
      (WidgetTester tester) async {
    await open(tester);
    expect(find.text('1–25 of 60'), findsOneWidget);
    expect(find.text('Post 26'), findsNothing);
    await tester.tap(_key('dv-admin-page-3'));
    await settle(tester);
    expect(find.text('51–60 of 60'), findsOneWidget);
    expect(find.text('Post 60'), findsOneWidget);
  });

  testWidgets('search, filter and sort are asked of the database',
      (WidgetTester tester) async {
    await open(tester);
    await tester.enterText(
        find.descendant(
            of: _key('dv-admin-search'), matching: find.byType(EditableText)),
        'hello');
    await settle(tester);
    expect(find.text('Hello world'), findsOneWidget);
    expect(find.text('1–1 of 1'), findsOneWidget);
    await tester.enterText(
        find.descendant(
            of: _key('dv-admin-search'), matching: find.byType(EditableText)),
        '');
    await settle(tester);

    await tester.tap(_key('dv-admin-filter-field'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Published').last);
    await tester.pumpAndSettle();
    await tester.tap(_key('dv-admin-filter-value'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('true').last);
    await settle(tester);
    expect(find.text('1–25 of 30'), findsOneWidget);
    expect(find.text('Post 1'), findsNothing, reason: 'odd posts are drafts');

    await tester.tap(_key('dv-admin-sort-id'));
    await settle(tester);
    await tester.tap(_key('dv-admin-sort-id'));
    await settle(tester);
    expect(find.text('post-60'), findsOneWidget,
        reason: 'sorted Z to A, the last post comes first');
    expect(find.text('post-02'), findsNothing);
  });

  testWidgets('ticked records are published, each asked of the policy',
      (WidgetTester tester) async {
    refusedUpdates.add('post-03');
    await open(tester);
    await tester.tap(_key('dv-admin-record-check-post-01'));
    await tester.tap(_key('dv-admin-record-check-post-03'));
    await tester.pumpAndSettle();
    expect(find.text('Publish 2 records'), findsOneWidget);
    await tester.tap(_key('dv-admin-bulk-set-published-true'));
    await settle(tester);
    expect((await tester.runAsync(() => stored('post-01')))!.published, isTrue);
    expect((await tester.runAsync(() => stored('post-03')))!.published, isFalse,
        reason: 'the policy refused this one, so it is left alone');
    expect(find.textContaining('Changed 1 record.'), findsOneWidget);
    expect(find.textContaining('1 record not allowed'), findsOneWidget);
  });

  testWidgets('ticked records are deleted after asking',
      (WidgetTester tester) async {
    await open(tester);
    await tester.tap(_key('dv-admin-record-check-post-01'));
    await tester.pumpAndSettle();
    await tester.tap(_key('dv-admin-bulk-delete'));
    await tester.pumpAndSettle();
    await tester.tap(_key('dv-admin-bulk-delete-confirm'));
    await settle(tester);
    expect(await tester.runAsync(() => stored('post-01')), isNull);
    expect(find.text('1–25 of 59'), findsOneWidget);
  });

  testWidgets('a hidden column stays hidden for this person',
      (WidgetTester tester) async {
    await open(tester);
    expect(find.text('Post 2'), findsOneWidget);
    await tester.tap(_key('dv-admin-columns'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title').last);
    await tester.pumpAndSettle();
    expect(find.text('Post 2'), findsNothing);
    expect(await preferences.read('table:Post'), <String, Object?>{
      'hidden': <String>['title'],
    });

    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(find.text('Post 2'), findsNothing,
        reason: 'the choice is read back when the admin opens again');
    expect(find.text('post-02'), findsOneWidget);
  });

  testWidgets('every control is named, and its tooltip says the same',
      (WidgetTester tester) async {
    await open(tester);
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.tap(_key('dv-admin-record-check-post-01'));
    await tester.pumpAndSettle();
    for (final String key in <String>[
      'dv-admin-sort-title',
      'dv-admin-next',
      'dv-admin-previous',
      'dv-admin-page-2',
      'dv-admin-columns',
      'dv-admin-check-all',
      'dv-admin-record-check-post-01',
      'dv-admin-filter-field',
      'dv-admin-bulk-delete',
      'dv-admin-bulk-export',
    ]) {
      final String label = tester.getSemantics(_key(key)).label;
      expect(label, isNotEmpty, reason: key);
      expect(
        find.descendant(
            of: _key(key),
            matching: find.byWidgetPredicate((Widget w) =>
                w is DVTooltipTarget &&
                w.label != null &&
                label.startsWith(w.label!))),
        findsWidgets,
        reason: '$key is named "$label" and its tooltip should say so',
      );
    }
    semantics.dispose();
  });
}
