// What the generated backend tells Studio about each model.
//
// Studio on a web-server binary reads and edits records through the admin
// mount, and the backend cannot import the generated model classes to find
// them: those carry Flutter widgets. So the model generator writes, beside the
// public page specs, where each model's rows are -- the table, the key the
// generated find() uses, which fields are sensitive, whether rows belong to a
// tenant -- and the backend hands that to the admin server it mounts.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:dartvel_core/dartvel.dart' show DVStudioFieldSpec, DVStudioModelSpec;
import 'package:dartvel_cli/src/generators/model_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<Directory> project() async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_studio_models_');
  Directory(p.join(root.path, '.dart_tool')).createSync();
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'backend', 'functions'))
      .createSync(recursive: true);
  File(p.join(root.path, 'lib', 'models', 'account.dart'))
    ..createSync(recursive: true)
    ..writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel(tenantScoped: true, softDelete: true)
@pragma('vm:entry-point')
class _Account {
  final int rank;
  final String id;
  final String name;
  @DVModel.sensitiveField()
  final String secret;
  @DVModel.sensitiveField(encrypted: true)
  final String? taxNumber;
  final DateTime? joined;
  const _Account({required this.rank, required this.id, required this.name, required this.secret, this.taxNumber, this.joined});
}
''');
  File(p.join(root.path, 'lib', 'models', 'note.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel(version: false)
@pragma('vm:entry-point')
class _Note {
  final int order;
  final bool done;
  const _Note({required this.order, required this.done});
}
''');
  return root;
}

/// The one spec in [source] for [model], as written.
String spec(String source, String model) {
  final int start = source.indexOf("DVStudioModelSpec(\n    model: '$model'");
  expect(start, isNot(-1), reason: 'no Studio spec for $model in\n$source');
  final int end = source.indexOf('\n  ),', start);
  return source.substring(start, end);
}

void main() {
  claimOnStart();
  late Directory root;
  setUp(() async => root = await project());
  tearDown(() => root.deleteSync(recursive: true));

  test('every model has a spec naming its table, key and fields', () async {
    await ModelGenerator.generate(
        root: root.path, pkgName: 'shop', buildId: 'b');
    final String pages = File(
            p.join(root.path, 'lib', 'dartvel_client', 'model_pages.g.dart'))
        .readAsStringSync();

    expect(pages, isNot(contains('package:flutter')));
    expect(pages, contains('List<DVStudioModelSpec> dartvelStudioModels'));

    final String account = spec(pages, 'Account');
    expect(account, contains("table: 'accounts'"));
    // The key generated find() uses: the String id, not the first field.
    expect(account, contains("key: 'id'"));
    expect(account, contains('tenantScoped: true'));
    expect(account, contains('softDelete: true'));
    expect(account,
        contains("DVStudioFieldSpec(name: 'secret', type: 'String', sensitive: true)"));
    expect(account, contains("DVStudioFieldSpec(name: 'joined', type: 'DateTime?')"));
    // Studio writes a sensitive field without reading it, so it has to know
    // which ones the model seals, or it would store one in the clear.
    expect(account,
        contains("DVStudioFieldSpec(name: 'taxNumber', type: 'String?', sensitive: true, encrypted: true)"));

    final String note = spec(pages, 'Note');
    // No String field: the first field is the key, as the model's own.
    expect(note, contains("key: 'order'"));
    expect(note, contains('versioned: false'));
  });

  test('the models are also written as a manifest a development server reads',
      () async {
    await ModelGenerator.generate(
        root: root.path, pkgName: 'shop', buildId: 'b');
    final File manifest =
        File(p.join(root.path, '.dart_tool', 'dartvel_studio_models.json'));

    expect(manifest.existsSync(), isTrue);
    final List<Object?> models =
        (jsonDecode(manifest.readAsStringSync()) as Map)['models'] as List<Object?>;
    final DVStudioModelSpec account = DVStudioModelSpec.fromManifest(
      (models.cast<Map>().firstWhere((Map m) => m['model'] == 'Account'))
          .cast<String, Object?>(),
    );
    expect(account.table, 'accounts');
    expect(account.key, 'id');
    expect(account.tenantScoped, isTrue);
    expect(
      account.fields.firstWhere((DVStudioFieldSpec f) => f.name == 'secret').sensitive,
      isTrue,
    );
    expect(
      account.fields.firstWhere((DVStudioFieldSpec f) => f.name == 'taxNumber').encrypted,
      isTrue,
    );
    expect(
      account.fields.firstWhere((DVStudioFieldSpec f) => f.name == 'secret').encrypted,
      isFalse,
    );
  });

  test('a non-nullable field with a default is marked so; every other '
      'non-nullable field is one the model cannot do without', () async {
    File(p.join(root.path, 'lib', 'models', 'ticket.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
@pragma('vm:entry-point')
class _Ticket {
  final String id;
  final DateTime opensAt;
  final int seats;
  final String? note;
  const _Ticket({required this.id, required this.opensAt, this.seats = 10, this.note});
}
''');
    await ModelGenerator.generate(
        root: root.path, pkgName: 'shop', buildId: 'b');
    final String ticket = spec(
      File(p.join(root.path, 'lib', 'dartvel_client', 'model_pages.g.dart'))
          .readAsStringSync(),
      'Ticket',
    );
    expect(ticket,
        contains("DVStudioFieldSpec(name: 'opensAt', type: 'DateTime')"));
    expect(ticket, contains("DVStudioFieldSpec(name: 'seats', type: 'int', hasDefault: true)"),
        reason: 'a record without it reads the default');
    expect(ticket, contains("DVStudioFieldSpec(name: 'note', type: 'String?')"));

    final List<Object?> models = (jsonDecode(File(
                p.join(root.path, '.dart_tool', 'dartvel_studio_models.json'))
            .readAsStringSync()) as Map)['models'] as List<Object?>;
    final DVStudioModelSpec read = DVStudioModelSpec.fromManifest(
      (models.cast<Map>().firstWhere((Map m) => m['model'] == 'Ticket'))
          .cast<String, Object?>(),
    );
    expect(<String>[
      for (final DVStudioFieldSpec field in read.fields)
        if (field.mandatory) field.name,
    ], <String>['id', 'opensAt']);
  });

  test('an enum field carries its values, and a field naming another model '
      'carries the relation', () async {
    File(p.join(root.path, 'lib', 'models', 'order.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

enum OrderStatus { placed, roasting, shipped }

enum Size {
  small('S'),
  large('L');

  const Size(this.label);
  final String label;
}

@DVModel()
@pragma('vm:entry-point')
class _Order {
  final String id;
  final OrderStatus? status;
  final Size? size;
  final String accountId;
  final List<String> tags;
  final Map<String, Object?>? extras;
  const _Order({required this.id, this.status, this.size, required this.accountId, required this.tags, this.extras});
}
''');
    await ModelGenerator.generate(
        root: root.path, pkgName: 'shop', buildId: 'b');
    final String order = spec(
      File(p.join(root.path, 'lib', 'dartvel_client', 'model_pages.g.dart'))
          .readAsStringSync(),
      'Order',
    );

    expect(
      order,
      contains("DVStudioFieldSpec(name: 'status', type: 'OrderStatus?', "
          "options: <String>['placed', 'roasting', 'shipped'])"),
    );
    expect(
      order,
      contains("DVStudioFieldSpec(name: 'size', type: 'Size?', "
          "options: <String>['small', 'large'])"),
    );
    expect(
      order,
      contains("DVStudioFieldSpec(name: 'accountId', type: 'String', "
          "relation: 'Account')"),
    );
    expect(order,
        contains("DVStudioFieldSpec(name: 'tags', type: 'List<String>')"));
  });

  test('each model names the field its records are called by', () async {
    File(p.join(root.path, 'lib', 'models', 'album.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
@pragma('vm:entry-point')
class const _Album({
  required final String id,
  required final String slug,
  @DVModel.pageTitle() required final String headline,
});
''');
    await ModelGenerator.generate(
        root: root.path, pkgName: 'shop', buildId: 'b');
    final String pages = File(
            p.join(root.path, 'lib', 'dartvel_client', 'model_pages.g.dart'))
        .readAsStringSync();
    // Declared with @DVModel.pageTitle().
    expect(spec(pages, 'Album'), contains("titleField: 'headline'"));
    // Not declared: a field called name, as the record's page reads it.
    expect(spec(pages, 'Account'), contains("titleField: 'name'"));
    // No text field at all: no title, and Studio shows the key.
    expect(spec(pages, 'Note'), isNot(contains('titleField')));

    final List<Object?> models = (jsonDecode(File(
                p.join(root.path, '.dart_tool', 'dartvel_studio_models.json'))
            .readAsStringSync()) as Map)['models'] as List<Object?>;
    final Map<Object?, Object?> album =
        models.cast<Map>().firstWhere((Map m) => m['model'] == 'Album');
    expect(album['titleField'], 'headline');
  });

  test('a status field is named in the spec, with what waits and its actions',
      () async {
    File(p.join(root.path, 'lib', 'models', 'review.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
@pragma('vm:entry-point')
class const _Review({
  required final String id,
  required final String body,
  @DVModel.statusField(
    waiting: 'pending',
    actions: <String, String>{'Approve': 'approved', "Reject": 'rejected'},
  )
  final String status = 'pending',
});
''');
    await ModelGenerator.generate(
        root: root.path, pkgName: 'shop', buildId: 'b');
    final String review = spec(
      File(p.join(root.path, 'lib', 'dartvel_client', 'model_pages.g.dart'))
          .readAsStringSync(),
      'Review',
    );
    expect(
      review,
      contains("status: DVStudioStatusSpec(field: 'status', waiting: 'pending', "
          "actions: <String, String>{'Approve': 'approved', 'Reject': 'rejected'})"),
    );
    // The field is still an ordinary field.
    expect(review, contains("DVStudioFieldSpec(name: 'status', type: 'String', hasDefault: true)"));
    // The file names what it uses: a spec the import does not show is a
    // backend that does not compile (it is excluded from the app's analyze).
    final String imports = File(
            p.join(root.path, 'lib', 'dartvel_client', 'model_pages.g.dart'))
        .readAsLinesSync()
        .firstWhere((String line) => line.startsWith('import '));
    expect(imports, contains('DVStudioStatusSpec'));

    final List<Object?> models = (jsonDecode(File(
                p.join(root.path, '.dart_tool', 'dartvel_studio_models.json'))
            .readAsStringSync()) as Map)['models'] as List<Object?>;
    final DVStudioModelSpec read = DVStudioModelSpec.fromManifest(
        (models.cast<Map>().firstWhere((Map m) => m['model'] == 'Review'))
            .cast<String, Object?>());
    expect(read.status?.waiting, 'pending');
    expect(read.status?.actions['Reject'], 'rejected');
  });

  test('a status field the generator cannot read is refused, not skipped',
      () async {
    File(p.join(root.path, 'lib', 'models', 'review.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

const String held = 'pending';

@DVModel()
@pragma('vm:entry-point')
class const _Review({
  required final String id,
  @DVModel.statusField(waiting: held) final String status = 'pending',
});
''');
    await expectLater(
      ModelGenerator.generate(root: root.path, pkgName: 'shop', buildId: 'b'),
      throwsA(isA<StateError>().having((StateError e) => e.message, 'message',
          contains('statusField'))),
    );
  });

  test('a module\'s models are specified under the module, resolving their '
      'table through its mount', () async {
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('''
name: notes
dartvel:
  module:
    id: notes
''');
    await ModelGenerator.generate(
        root: root.path, pkgName: 'notes', buildId: 'b');
    final String pages = File(
            p.join(root.path, 'lib', 'dartvel_client', 'model_pages.g.dart'))
        .readAsStringSync();

    final String note = spec(pages, 'Note');
    expect(note, contains("module: 'notes'"));
    expect(note, contains('data: _dvModule'));
  });

  test('a mounted module\'s models are given to the admin beside the '
      'application\'s', () async {
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('''
name: shop
dartvel:
  modules:
    notes:
      source: { path: modules/notes }
      mount: /notes
      deployment: embedded
      data: schema-isolated
''');
    final Directory module = Directory(p.join(root.path, 'modules', 'notes'))
      ..createSync(recursive: true);
    File(p.join(module.path, 'pubspec.yaml')).writeAsStringSync('''
name: shop_notes
dartvel:
  module:
    id: notes
''');
    File(p.join(module.path, 'lib', 'models', 'memo.dart'))
      ..createSync(recursive: true)
      ..writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
@pragma('vm:entry-point')
class _Memo {
  final String id;
  final String text;
  const _Memo({required this.id, required this.text});
}
''');
    Directory(p.join(module.path, 'lib', 'dartvel_client'))
        .createSync(recursive: true);
    await ModelGenerator.generate(
        root: module.path, pkgName: 'shop_notes', buildId: 'b');
    await ModelGenerator.generate(
        root: root.path, pkgName: 'shop', buildId: 'b');
    await BackendGenerator.generate(
      root: root.path,
      backendDir: 'lib/backend',
      pkgName: 'shop',
      buildId: 'b',
      backendHost: '127.0.0.1',
      backendPort: 3000,
      apiBasePath: '/api',
    );
    final String routes = File(
            p.join(root.path, '.dart_tool', 'dartvel_backend_routes.g.dart'))
        .readAsStringSync();

    final RegExpMatch? imported = RegExp(
      r"import 'package:shop_notes/dartvel_client/model_pages\.g\.dart' "
      r'as (\w+) show dartvelStudioModels;',
    ).firstMatch(routes);
    expect(imported, isNotNull,
        reason: 'the module\'s model specs are not imported');
    expect(
      routes,
      contains('...dartvelStudioModels, ...${imported!.group(1)}.dartvelStudioModels'),
    );
    // And its models are registered on the server -- their rules, codecs
    // and probes -- as the application's are, so Studio and the data API
    // hold a module's records to the rules its models declare.
    final RegExpMatch? registered = RegExp(
      r"import 'package:shop_notes/dartvel_client/models_server\.g\.dart' "
      r'as (\w+) show registerDartvelModels;',
    ).firstMatch(routes);
    expect(registered, isNotNull,
        reason: 'the module\'s server models are not imported');
    final int registration = routes.indexOf('void dartvelRegisterServerModels() {');
    expect(registration, greaterThan(-1));
    expect(routes.substring(registration, routes.indexOf('\n}', registration)),
        contains('${registered!.group(1)}.registerDartvelModels();'));
  });

  test('the backend mounts the admin with the specs and the database',
      () async {
    await ModelGenerator.generate(
        root: root.path, pkgName: 'shop', buildId: 'b');
    await BackendGenerator.generate(
      root: root.path,
      backendDir: 'lib/backend',
      pkgName: 'shop',
      buildId: 'b',
      backendHost: '127.0.0.1',
      backendPort: 3000,
      apiBasePath: '/api',
    );
    final String routes = File(
            p.join(root.path, '.dart_tool', 'dartvel_backend_routes.g.dart'))
        .readAsStringSync();

    expect(routes, contains('dartvelStudioModels'));
    // The pages Studio publishes are served to the web app, ahead of the
    // application's routes and of the admin.
    expect(routes, contains('core.DVPublishedPages(database: '));
    // dartvel dev hands its backend a development grant, and the admin
    // serves the browser holding it.
    expect(routes, contains('core.DVStudioDevGrant? studioDevGrant'));
    expect(routes, contains('devGrant: studioDevGrant'));
    expect(routes, contains('await publishedPages.respond(request) ?? '));
    // And the server asks them before it answers an unknown path with a 404,
    // or a published page would be reported missing to a crawler.
    expect(routes, contains('publishedRoutes: publishedPages?.routes'));
    expect(
      routes,
      contains('core.DVAdminServer(mount: admin, root: adminRoot, '
          'models: dartvelStudioModels, database: dartvelDatabase'),
    );
    // Studio's pages are the application's shell rendered for its routes,
    // so the admin server renders from the web root every page comes from,
    // and Studio's code is handed over in memory by the binary.
    expect(routes, contains('webRoot: spaRoot'));
    expect(routes, contains("title: 'Studio · shop'"));
    expect(routes, contains('studioParts: studioParts'));
    expect(
        RegExp(r'Map<String, Uint8List> studioParts = const <String, Uint8List>\{\}')
            .allMatches(routes)
            .length,
        2,
        reason: 'startBackend and dartvelMain both take Studio\'s code');
  });

  group('@DVModel(workflow: true)', () {
    void article(String annotation) =>
        File(p.join(root.path, 'lib', 'models', 'article.dart'))
            .writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

$annotation
@pragma('vm:entry-point')
class _Article {
  final String id;
  final String title;
  const _Article({required this.id, required this.title});
}
''');

    test('the spec the server and Studio read says the model has the '
        'workflow, and a model that did not ask says nothing', () async {
      article('@DVModel(workflow: true)');
      await ModelGenerator.generate(
          root: root.path, pkgName: 'shop', buildId: 'b');
      final String pages = File(
              p.join(root.path, 'lib', 'dartvel_client', 'model_pages.g.dart'))
          .readAsStringSync();
      expect(spec(pages, 'Article'), contains('workflow: true'));
      expect(spec(pages, 'Note'), isNot(contains('workflow')));

      final List<Object?> models = (jsonDecode(File(
                  p.join(root.path, '.dart_tool', 'dartvel_studio_models.json'))
              .readAsStringSync()) as Map)['models'] as List<Object?>;
      DVStudioModelSpec read(String name) => DVStudioModelSpec.fromManifest(
            (models.cast<Map>().firstWhere((Map m) => m['model'] == name))
                .cast<String, Object?>(),
          );
      expect(read('Article').workflow, isTrue);
      expect(read('Note').workflow, isFalse);
    });

    test('a module\'s model carries it too', () async {
      article('@DVModel(workflow: true)');
      File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('''
name: blog
dartvel:
  module:
    id: blog
''');
      await ModelGenerator.generate(
          root: root.path, pkgName: 'blog', buildId: 'b');
      final String written = spec(
        File(p.join(root.path, 'lib', 'dartvel_client', 'model_pages.g.dart'))
            .readAsStringSync(),
        'Article',
      );
      expect(written, contains('workflow: true'));
      expect(written, contains("module: 'blog'"));
    });

    test('a device-only model cannot have it: there is no server to publish '
        'to', () async {
      article('@DVModel(local: true, workflow: true)');
      await expectLater(
        ModelGenerator.generate(root: root.path, pkgName: 'shop', buildId: 'b'),
        throwsA(isA<StateError>().having(
          (StateError e) => e.message,
          'message',
          allOf(contains('local: true'), contains('workflow: true')),
        )),
      );
    });

    test('the page that says it shows the model\'s records is where a draft '
        'is previewed, and its route is the page file\'s', () async {
      article('@DVModel(workflow: true, generatePages: false)');
      File(p.join(root.path, 'lib', 'pages', 'news', '[id].page.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync('''
import 'package:flutter/widgets.dart';
import '../../dartvel_client/dartvel_client.dart';

@DVPage(title: 'News', record: Article)
Widget _newsPage(BuildContext context) => const SizedBox();
''');
      await ModelGenerator.generate(
          root: root.path, pkgName: 'shop', buildId: 'b');
      final String pages = File(
              p.join(root.path, 'lib', 'dartvel_client', 'model_pages.g.dart'))
          .readAsStringSync();
      expect(spec(pages, 'Article'), contains("page: '/news/:id'"));
      expect(spec(pages, 'Note'), isNot(contains('page:')));
      final List<Object?> models = (jsonDecode(File(
                  p.join(root.path, '.dart_tool', 'dartvel_studio_models.json'))
              .readAsStringSync()) as Map)['models'] as List<Object?>;
      expect(
        (models.cast<Map>().firstWhere((Map m) => m['model'] == 'Article'))['page'],
        '/news/:id',
      );
    });

    test('a generated record page is the preview page when nothing else says',
        () async {
      article('@DVModel(workflow: true)');
      await ModelGenerator.generate(
          root: root.path, pkgName: 'shop', buildId: 'b');
      final String pages = File(
              p.join(root.path, 'lib', 'dartvel_client', 'model_pages.g.dart'))
          .readAsStringSync();
      expect(spec(pages, 'Article'), contains("page: '/articles/:id'"));
    });

    test('a page naming a model whose fields its route cannot fill stops the '
        'build', () async {
      article('@DVModel(workflow: true, generatePages: false)');
      File(p.join(root.path, 'lib', 'pages', 'news', '[slug].page.dart'))
        ..createSync(recursive: true)
        ..writeAsStringSync('''
@DVPage(title: 'News', record: Article)
Widget _newsPage(BuildContext context) => const SizedBox();
''');
      await expectLater(
        ModelGenerator.generate(root: root.path, pkgName: 'shop', buildId: 'b'),
        throwsA(isA<StateError>().having((StateError e) => e.message,
            'message', allOf(contains('slug'), contains('Article')))),
      );
    });

    test('the model\'s own save() and destroy() are refused, with the words '
        'Studio uses, and a model without the workflow saves as before',
        () async {
      article('@DVModel(workflow: true)');
      await ModelGenerator.generate(
          root: root.path, pkgName: 'shop', buildId: 'b');
      final String models = File(
              p.join(root.path, 'lib', 'dartvel_client', 'models.g.dart'))
          .readAsStringSync();
      String member(String model, String signature) {
        final int start = models.indexOf(signature);
        expect(start, isNot(-1), reason: '$signature in $model');
        return models.substring(start, models.indexOf('\n  }', start));
      }

      final String save = member('Article', 'static Future<Article> save(');
      expect(save, contains("throw const DVWorkflowWriteRefused('Article')"));
      expect(save.indexOf('DVWorkflowWriteRefused'),
          lessThan(save.indexOf('.write(')),
          reason: 'refused before anything is written');
      expect(member('Article', 'static Future<void> destroy(Article model)'),
          contains("throw const DVWorkflowWriteRefused('Article')"));
      expect(member('Note', 'static Future<Note> save('),
          isNot(contains('DVWorkflowWriteRefused')));
    });

    test('the backend runs the scheduled publishes', () async {
      article('@DVModel(workflow: true)');
      await ModelGenerator.generate(
          root: root.path, pkgName: 'shop', buildId: 'b');
      await BackendGenerator.generate(
        root: root.path,
        backendDir: 'lib/backend',
        pkgName: 'shop',
        buildId: 'b',
        backendHost: '127.0.0.1',
        backendPort: 3000,
        apiBasePath: '/api',
      );
      final String routes = File(
              p.join(root.path, '.dart_tool', 'dartvel_backend_routes.g.dart'))
          .readAsStringSync();
      expect(routes, contains('adminServer?.api.startWorkflowSchedules()'));
    });
  });
}

// A fresh deployment has no Studio owner. The generated backend asks the
// mount to print a one-time setup code as it starts, so the first person who
// can read the log claims Studio at <mount>/setup instead of somebody running
// `dartvel admin grant` on the server.
void claimOnStart() {
  test('the backend prints a setup code on a start with no Studio owner',
      () async {
    final Directory root = await project();
    addTearDown(() => root.deleteSync(recursive: true));
    await BackendGenerator.generate(
      root: root.path,
      backendDir: 'lib/backend',
      pkgName: 'shop',
      buildId: 'b',
      backendHost: '127.0.0.1',
      backendPort: 3000,
      apiBasePath: '/api',
    );
    final String routes = File(
            p.join(root.path, '.dart_tool', 'dartvel_backend_routes.g.dart'))
        .readAsStringSync();
    expect(routes, contains('await adminServer?.announceSetupCode()'));
    // After the server is constructed, so the mount and its grant are known.
    expect(routes.indexOf('await adminServer?.announceSetupCode()'),
        greaterThan(routes.indexOf('core.DVAdminServer(')));
  });
}
