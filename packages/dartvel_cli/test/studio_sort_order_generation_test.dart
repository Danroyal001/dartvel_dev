// A data model names the field its records are ordered by with
// `@DVModel.sortOrder()`, and Studio's Data table lets a person drag its rows
// (or move them with the keyboard) to set that order. The generator carries
// the mark to Studio in both the compiled spec and the development manifest.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:dartvel_core/dartvel.dart' show DVStudioFieldSpec, DVStudioModelSpec;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('dartvel_sort_order_');
    Directory(p.join(root.path, '.dart_tool')).createSync();
    Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
    File(p.join(root.path, 'lib', 'models', 'slide.dart'))
      ..createSync(recursive: true)
      ..writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel(generatePages: false)
@pragma('vm:entry-point')
class const _Slide({
  required final String id,
  required final String title,
  @DVModel.sortOrder() final int position = 0,
  final int views = 0,
});
''');
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('the field marked as the sort order says so to Studio, and no other does', () async {
    await ModelGenerator.generate(root: root.path, pkgName: 'deck', buildId: 'b');
    final String pages = File(p.join(root.path, 'lib', 'dartvel_client', 'model_pages.g.dart')).readAsStringSync();
    expect(pages, contains("DVStudioFieldSpec(name: 'position', type: 'int', sortOrder: true, hasDefault: true)"));
    expect(pages, contains("DVStudioFieldSpec(name: 'views', type: 'int', hasDefault: true)"));

    final List<Object?> models = (jsonDecode(File(p.join(root.path, '.dart_tool', 'dartvel_studio_models.json')).readAsStringSync()) as Map)['models'] as List<Object?>;
    final DVStudioModelSpec slide = DVStudioModelSpec.fromManifest(
        models.cast<Map>().firstWhere((Map m) => m['model'] == 'Slide').cast<String, Object?>());
    expect(slide.fields.firstWhere((DVStudioFieldSpec f) => f.name == 'position').sortOrder, isTrue);
    expect(slide.fields.firstWhere((DVStudioFieldSpec f) => f.name == 'views').sortOrder, isFalse);
  });

  test('the mark survives the trip to Studio', () {
    const DVStudioFieldSpec field = DVStudioFieldSpec(name: 'position', type: 'int', sortOrder: true);
    expect(field.toJson()['sortOrder'], isTrue);
    expect(DVStudioFieldSpec.fromJson(field.toJson()).sortOrder, isTrue);
    expect(const DVStudioFieldSpec(name: 'views', type: 'int').toJson().containsKey('sortOrder'), isFalse);
  });
}
