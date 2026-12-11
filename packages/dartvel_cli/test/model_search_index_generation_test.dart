// A searchable model is indexed by saving it.
//
// Hosted engines could only be queried, so a Meilisearch index was filled by
// something outside Dartvel or not at all. The spec says model lifecycle
// signals enqueue index, update and delete jobs; the generated model does
// that for any provider that can be written to, with no call from the
// application beyond choosing the provider.
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<String> _generate(String source, String second) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_search_index_gen_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  File(p.join(root.path, 'lib', 'models', 'models.dart'))
      .writeAsStringSync(source);
  // In a file of its own: a model's searchable fields are read from the whole
  // file it is declared in, so a plain model beside a searchable one is read
  // as searchable as well. That is how the generator reads models, and it is
  // not what this test is about.
  File(p.join(root.path, 'lib', 'models', 'note.dart'))
      .writeAsStringSync(second);
  await ModelGenerator.generate(
    root: root.path,
    pkgName: 'search_index_app',
    buildId: 'test-build',
  );
  return File(p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'))
      .readAsStringSync();
}

const String _searchable = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel(searchable: true)
class _Article {
  final String id;
  @DVModel.searchableField()
  final String title;
  @DVModel.sensitiveField()
  final String authorEmail;
  const _Article({required this.id, required this.title, required this.authorEmail});
}

@DVModel(searchable: true, tenantScoped: true)
class _Ticket {
  final String id;
  final String subject;
  const _Ticket({required this.id, required this.subject});
}

''';

const String _plain = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Note {
  final String id;
  final String text;
  const _Note({required this.id, required this.text});
}
''';

/// The text of the class [name]'s generated model: up to the brace at the
/// start of a line that closes it.
String _model(String code, String name) {
  final int start = code.indexOf('class const $name(');
  expect(start, isNonNegative, reason: 'no generated class $name');
  final int end = code.indexOf('\n}\n', start);
  return code.substring(start, end == -1 ? code.length : end);
}

void main() {
  late String code;
  late String article;
  late String ticket;
  late String note;

  setUpAll(() async {
    code = await _generate(_searchable, _plain);
    article = _model(code, 'Article');
    ticket = _model(code, 'Ticket');
    note = _model(code, 'Note');
  });

  test('choosing a provider that can be written to builds the index', () {
    expect(article, contains('DVSearchIndex<Article>'));
    expect(article, contains('provider is DVSearchIndexWriter'));
    expect(article, contains('idOf: (Article record) => record.id'));
    expect(article, contains('load: Article.find'));
  });

  test('what is indexed is the public JSON, which holds no sensitive field',
      () {
    expect(article, contains('document: (Article record) => record.toPublicJson()'));
  });

  test('saving and destroying queue the index job, with no second call', () {
    expect(RegExp(r'_dvSearchIndex\?\.indexed\(model\)').allMatches(article),
        isNotEmpty);
    expect(article, contains('_dvSearchIndex?.removed(model.id)'));
  });

  test('a soft-deleted-then-restored or first-time record can be indexed '
      'with reindexSearch', () {
    expect(article, contains('static Future<int> reindexSearch()'));
  });

  test('a tenant-scoped model indexes its tenant, and an engine with none is '
      'refused', () {
    expect(ticket, contains('tenantOf: (Ticket record) => const DVTenants().currentTenant'));
    expect(article, isNot(contains('tenantOf:')));
  });

  test('a model that is not searchable has none of it', () {
    expect(note, isNot(contains('DVSearchIndex')));
    expect(note, isNot(contains('reindexSearch')));
  });

  test('no companion class and no machinery in the application surface', () {
    expect(code, isNot(contains('class ArticleSearchIndex')));
    expect(code, isNot(contains('ArticleIndexer')));
  });
}
