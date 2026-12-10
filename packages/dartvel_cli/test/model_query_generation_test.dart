// A generated model has typed queries: `Post.where((post) => ...)`.
//
// The Models section of NEW_SPEC.md lists "Queries" among what a data model
// generates. Until now a model had `all()` and `find(key)` only.
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _post = '''
import 'package:dartvel_core/dartvel.dart';

enum PostState { draft, live }

@DVModel(softDelete: true)
class _Post {
  final String id;
  final String title;
  final int views;
  final double rating;
  final bool featured;
  final DateTime publishedAt;
  final DateTime? retractedAt;
  final String? subtitle;
  final PostState state;
  final PostState? previous;
  final List<String> tags;

  const _Post({
    required this.id,
    required this.title,
    required this.views,
    required this.rating,
    required this.featured,
    required this.publishedAt,
    this.retractedAt,
    this.subtitle,
    required this.state,
    this.previous,
    required this.tags,
  });
}
''';

const String _plain = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Tag {
  final String id;
  final String label;

  const _Tag({required this.id, required this.label});
}
''';

Future<String> _generate(String source) async {
  final Directory root = await Directory.systemTemp.createTemp('dartvel_query_gen_');
  try {
    Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
    Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
    File(p.join(root.path, 'lib', 'models', 'model.dart')).writeAsStringSync(source);
    await ModelGenerator.generate(
      root: root.path,
      pkgName: 'query_app',
      buildId: 'test-build',
    );
    return File(p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'))
        .readAsStringSync();
  } finally {
    root.deleteSync(recursive: true);
  }
}

void main() {
  late String generated;

  setUpAll(() async {
    generated = await _generate(_post);
  });

  test('the model gets query, where and orderBy entry points', () {
    expect(generated, contains('static DVQuery<Post> get query =>'));
    expect(generated, contains('static DVQuery<Post> where('));
    expect(
      generated,
      contains('DVWhere<Post> Function(DVRow<Post> row) predicate'),
    );
    expect(generated, contains('static DVQuery<Post> orderBy('));
  });

  test('every scalar field gets a typed member, nullable ones the null checks', () {
    expect(generated, contains(r'extension $PostFields on DVRow<Post>'));
    expect(generated, contains("DVTextField<Post> get id =>"));
    expect(generated, contains("DVNumberField<Post, int> get views =>"));
    expect(generated, contains("DVNumberField<Post, double> get rating =>"));
    expect(generated, contains("DVBoolField<Post> get featured =>"));
    expect(generated, contains("DVDateField<Post> get publishedAt =>"));
    expect(generated, contains("DVNullableDateField<Post> get retractedAt =>"));
    expect(generated, contains("DVNullableTextField<Post> get subtitle =>"));
    expect(
      generated,
      contains("DVEnumField<Post, PostState> get state =>"),
    );
    expect(
      generated,
      contains("DVNullableEnumField<Post, PostState> get previous =>"),
    );
    expect(generated, contains("const DVEnumField<Post, PostState>('state', PostState.values)"));
    // A list is stored as JSON text and has no predicate.
    final int start = generated.indexOf(r'extension $PostFields on DVRow<Post>');
    final String block = generated.substring(start, generated.indexOf('\n}\n', start));
    expect(block, isNot(contains('tags')));
  });

  test('soft delete: withDeleted is a query, and the companion class is gone', () {
    expect(generated, contains('static DVQuery<Post> get withDeleted => query.withDeleted;'));
    expect(generated, isNot(contains('class PostWithDeleted')));
  });

  test('the GraphQL list pages in the database when told how big a page is', () {
    expect(
      generated,
      contains("args: const <String, String>{'perPage': 'Int', 'page': 'Int', 'after': 'String'}"),
    );
    expect(generated, contains('Post.query.cursorPaginate(perPage: perPage, after: after)'));
    expect(generated, contains('Post.query.paginate('));
    expect(generated, contains("'PostPage'"));
    expect(generated, contains("'postsPage'"));
    expect(generated, contains("DVGraphQLField('hasMorePages', 'Boolean!')"));
    // The list a client sent no page size to is the whole list, as before.
    expect(generated, contains('return (await Post.all())'));
  });

  test('List and Table read a query a page at a time, and the admin pages', () {
    expect(generated, contains(r'extension $PostViews on DVQuery<Post>'));
    expect(generated, contains('Widget List({Widget Function(Post)? builder, int pageSize = 25})'));
    expect(generated, contains('Widget Table({int columns = 2'));
    expect(generated, contains('DVPagedModels<Post>('));
    expect(generated, contains('loadPage: (int page, int perPage) => query'));
    expect(generated, contains('.paginate(page: page, perPage: perPage)'));
    expect(generated, isNot(contains('load: all,')));
  });

  test('a model without soft delete has no withDeleted', () async {
    final String plain = await _generate(_plain);
    expect(plain, contains('static DVQuery<Tag> get query =>'));
    expect(plain, isNot(contains('get withDeleted')));
  });

  test('a field named like a query member is refused, naming the field', () async {
    for (final String name in <String>['where', 'orderBy', 'query']) {
      await expectLater(
        _generate('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Item {
  final String id;
  final String $name;
  const _Item({required this.id, required this.$name});
}
'''),
        throwsA(
          predicate(
            (Object e) => '$e'.contains('DV-QUERY-017') && '$e'.contains(name),
          ),
        ),
        reason: name,
      );
    }
  });
}
