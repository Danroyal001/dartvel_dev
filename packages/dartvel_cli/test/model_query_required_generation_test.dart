// A record lacking a field its model cannot do without cannot be read back,
// so reads leave it out. The generated query source names those fields, so
// the database leaves the record out of counts, sums and pages too, and a
// list's total matches what it shows.
import 'dart:io';

import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const String _models = '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Author {
  final String id;
  final String name;
  const _Author({required this.id, required this.name});
}

@DVModel()
class _Post {
  final String id;
  final String title;
  final DateTime publishAt;
  final String? summary;
  final int views;
  final Author writer;
  const _Post({required this.id, required this.title, required this.publishAt, this.summary, this.views = 0, required this.writer});
}
''';

void main() {
  late String code;
  setUpAll(() async {
    final Directory root = await Directory.systemTemp.createTemp('dartvel_required_gen_');
    try {
      Directory(p.join(root.path, 'lib', 'models')).createSync(recursive: true);
      Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
      File(p.join(root.path, 'lib', 'models', 'models.dart')).writeAsStringSync(_models);
      await ModelGenerator.generate(root: root.path, pkgName: 'required_app', buildId: 'b');
      code = File(p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart')).readAsStringSync();
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test('the query source names the fields a record cannot be read without', () {
    final int start = code.indexOf('class const Post(');
    expect(start, isNot(-1));
    final String post = code.substring(start);
    final RegExpMatch? source = RegExp(r'static DVQuery<Post> get query =>([\s\S]*?)\n      \)\);').firstMatch(post);
    expect(source, isNotNull);
    // Not nullable and no default: the key, title and publish time. A
    // nullable field, one with a default and a reference (loaded, and kept
    // by its foreign key) are not.
    expect(source!.group(1), contains("required: <String>['id', 'title', 'publishAt']"));
  });
}
