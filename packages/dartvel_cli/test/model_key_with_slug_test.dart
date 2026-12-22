// A data model with both an id and a slug is found by its id.
//
// The generator chose the field a record is stored and found under the same
// way it chose the field a page route carries: slug first. So on a model with
// `id` and `slug`, `Course.find(course.id)` looked the id up in the slug
// column and answered null -- no error, just a record that was not there --
// and every `courseId` reference pointed at slugs. The LMS twin hit it.
//
// The page route still carries the slug (`/courses/:slug`): looking a record
// up by its slug is the page's own, explicit path, and these tests hold both.
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

final String corePath = p.normalize(p.absolute('..', 'dartvel_core'));

const String _course = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class const _Course({
  required final String id,
  required final String slug,
  @DVModel.pageTitle() required final String title,
});
''';

Future<Directory> project(String model) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_model_key_slug_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('''
name: model_key_app
environment:
  sdk: ">=3.13.0 <4.0.0"
dependencies:
  dartvel_core:
    path: $corePath
''');
  File(p.join(root.path, 'lib', 'models', 'course.dart'))
      .writeAsStringSync(model);
  await ModelGenerator.generate(
      root: root.path, pkgName: 'model_key_app', buildId: 'test-build');
  return root;
}

/// The generated body of [member], up to the next member.
String bodyOf(String generated, String member) {
  final int start = generated.indexOf(member);
  expect(start, greaterThan(-1), reason: 'no $member was generated');
  final int end = generated.indexOf('\n  }\n', start);
  return generated.substring(start, end == -1 ? generated.length : end);
}

void main() {
  test('find(id) finds the record, and a slug is not mistaken for an id; '
      'the slug page still resolves', () async {
    final Directory root = await project(_course);
    File(p.join(root.path, 'bin', 'main.dart'))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';
import 'package:model_key_app/dartvel_client/dartvel_server.dart';
import 'package:model_key_app/dartvel_client/model_pages.g.dart';

Future<void> main() async {
  registerDartvelModels();
  const DVDatabase().configure(SqliteDVDatabaseAdapter.memory());
  await const DVDatabase().execute('CREATE TABLE IF NOT EXISTS courses (id TEXT, slug TEXT, title TEXT, _dv_version INTEGER NOT NULL DEFAULT 1, _dv_deleted_at TEXT)');
  await const Course(id: 'c-101', slug: 'intro-to-dart', title: 'Intro to Dart').save();
  await const Course(id: 'c-102', slug: 'c-101', title: 'A slug that looks like an id').save();

  print('by id: \${(await Course.find('c-101'))?.title}');
  print('by slug: \${(await Course.find('intro-to-dart'))?.title}');

  // Saving a loaded record again updates it under its id.
  final Course loaded = (await Course.find('c-101'))!;
  await Course(id: loaded.id, slug: 'intro-to-dart-2', title: 'Renamed').save(onConflict: DVConflict.lastWriteWins);
  print('count: \${(await Course.all()).length}');
  print('renamed: \${(await Course.find('c-101'))?.title}');

  print('route: \${Course.publicPageRoute}');
  print('paths: \${(await Course.publicStaticPaths()..sort())}');

  final DVPageDataResolver resolve = dvModelPageResolver(
    dartvelModelPages,
    (String sql, List<Object?> params) => const DVDatabase().query(sql, params),
  );
  final DVPageData? page = await resolve(const DVPageRequest(
    path: '/courses/intro-to-dart-2',
    pattern: '/courses/:slug',
    params: <String, String>{'slug': 'intro-to-dart-2'},
  ));
  print('page: \${page?.title} \${page?.visibility.name}');
}
''');
    final ProcessResult get = await Process.run(
        Platform.resolvedExecutable, <String>['pub', 'get'],
        workingDirectory: root.path);
    expect(get.exitCode, 0, reason: '${get.stdout}${get.stderr}');
    final ProcessResult run = await Process.run(
        Platform.resolvedExecutable, <String>['run', 'bin/main.dart'],
        workingDirectory: root.path);
    expect(run.exitCode, 0, reason: '${run.stdout}${run.stderr}');
    final String out = '${run.stdout}';
    expect(out, contains('by id: Intro to Dart'));
    // Not the course whose slug happens to read c-101.
    expect(out, isNot(contains('by id: A slug that looks like an id')));
    expect(out, contains('by slug: null'));
    expect(out, contains('count: 2'));
    expect(out, contains('renamed: Renamed'));
    expect(out, contains('route: /courses/:slug'));
    expect(out, contains('paths: [c-101, intro-to-dart-2]'));
    expect(out, contains('page: Renamed public'));
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('the client page looks the record up by its slug, not with find',
      () async {
    final Directory root = await project(_course);
    final String models = File(
            p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'))
        .readAsStringSync();
    final String page = bodyOf(models, 'static Widget publicPage(String slug)');
    expect(page, contains('row.slug.equals(value)'));
    expect(page, isNot(contains('find(value)')));
    // The key the record is stored and found under is its id.
    expect(models, contains('static Future<Course?> find(String id)'));
    expect(models, contains("key: 'id',"));
  });

  test('a model with a slug and no id is still found by its slug', () async {
    final Directory root = await project('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class const _Tag({required final String slug, required final String label});
''');
    final String models = File(
            p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'))
        .readAsStringSync();
    expect(models, contains('static Future<Tag?> find(String slug)'));
    expect(models, contains("publicPageRoute = '/tags/:slug'"));
    final String page = bodyOf(models, 'static Widget publicPage(String slug)');
    expect(page, contains('find(value)'));
  });
}
