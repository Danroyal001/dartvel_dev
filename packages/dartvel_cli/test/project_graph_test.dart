// The project graph: one answer to "what is this application made of".
//
// The inspectors in the spec are eight questions about the same artifact. Built
// the other way round -- a --json flag bolted onto commands that already exist
// -- each generator would answer from its own rediscovery of the source, and
// the answers would disagree at the edges.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/build/pwa_icons.dart';
import 'package:dartvel_cli/src/graph/project_graph.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<DartvelProjectGraph> graphFor(Map<String, String> files) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_graph_');
  addTearDown(() => root.deleteSync(recursive: true));
  for (final MapEntry<String, String> entry in files.entries) {
    final File file = File(p.join(root.path, entry.key));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(entry.value);
  }
  return DartvelProjectGraph.build(root: root.path, pkgName: 'graph_app');
}

void main() {
  test('the graph version is a contract, not a build stamp', () async {
    // It moves when the shape moves and at no other time. It went to 2 when
    // the graph started carrying modules, and to 3 when it started carrying
    // the platform settings Studio's Platforms screen shows, and to 4 when it
    // started carrying the compiled translations its Translations screen shows.
    final DartvelProjectGraph graph = await graphFor(<String, String>{});
    expect(graph.graphVersion, 4);
    expect(graph.toJson()['graphVersion'], 4);
  });

  test('the compiled catalogues are in the graph, for Studio', () async {
    final DartvelProjectGraph graph = await graphFor(<String, String>{
      'pubspec.yaml': 'name: graph_app\ndartvel:\n  i18n:\n    defaultLocale: fr\n',
      'lib/l10n/app_fr.arb':
          '{"@@locale": "fr", "home.title": "Bienvenue", "@home.title": {}}',
      'lib/l10n/app_en.arb': '{"@@locale": "en", "home.title": "Welcome"}',
      'lib/l10n/notes.txt': 'not a catalogue',
    });
    final Map<String, Object?> i18n =
        (graph.toJson()['i18n']! as Map).cast<String, Object?>();
    expect(i18n['defaultLocale'], 'fr');
    expect(i18n['messages'], <String, Object?>{
      'en': <String, String>{'home.title': 'Welcome'},
      'fr': <String, String>{'home.title': 'Bienvenue'},
    });
  });

  test('without dartvel.i18n.defaultLocale, en is the default when it exists',
      () async {
    final DartvelProjectGraph graph = await graphFor(<String, String>{
      'lib/l10n/app_de.arb': '{"a": "A"}',
      'lib/l10n/app_en.arb': '{"a": "A"}',
    });
    expect((graph.toJson()['i18n']! as Map)['defaultLocale'], 'en');
    expect((await graphFor(<String, String>{})).toJson()['i18n'],
        <String, Object?>{'defaultLocale': 'en', 'messages': <String, Object?>{}});
  });

  group('models', () {
    test('a model is named by its generated type, not its private input',
        () async {
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'lib/models/user.dart': '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _User {
  final String email;
  final int age;

  const _User({required this.email, required this.age});
}
''',
      });

      expect(graph.models.map((DVGraphModel m) => m.name), <String>['User']);
      expect(
        graph.models.single.fields.map((DVGraphField f) => '${f.type} ${f.name}'),
        <String>['String email', 'int age'],
      );
    });

    test('a field carries the source it was derived from', () async {
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'lib/models/user.dart': '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _User {
  final String email;

  const _User({required this.email});
}
''',
      });

      // The annotation line, not the `class` line. The spec says a node keeps
      // "the source mapping it was derived from", and what Dartvel read to
      // make this node is `@DVModel()`; it is also the first line of the
      // declaration, so opening it shows the class too.
      expect(graph.models.single.source, 'lib/models/user.dart:3');
    });

    test('a sensitive field is named but never valued', () async {
      // The rule the spec states for --json and MCP alike: an agent needs the
      // schema, and must not be handed the data.
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'lib/models/user.dart': '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _User {
  final String email;

  @DVModel.sensitiveField()
  final String taxId;

  const _User({required this.email, required this.taxId});
}
''',
      });

      final List<DVGraphField> fields = graph.models.single.fields;
      final DVGraphField taxId =
          fields.firstWhere((DVGraphField f) => f.name == 'taxId');
      expect(taxId.sensitive, isTrue);
      expect(fields.firstWhere((DVGraphField f) => f.name == 'email').sensitive,
          isFalse);

      // Serialized, the flag is present and there is no value anywhere.
      final Map<String, Object?> json =
          (graph.toJson()['models']! as List<Object?>).first!
              as Map<String, Object?>;
      final List<Object?> jsonFields = json['fields']! as List<Object?>;
      final Map<String, Object?> jsonTaxId = jsonFields
          .cast<Map<String, Object?>>()
          .firstWhere((Map<String, Object?> f) => f['name'] == 'taxId');
      expect(jsonTaxId['sensitive'], isTrue);
      expect(jsonTaxId.containsKey('value'), isFalse);
    });
  });

  group('routes', () {
    test('a page becomes a route with its source', () async {
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'lib/pages/index.page.dart': '''
import 'package:flutter/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';

@DVPage(title: 'Home')
Widget _homePage(BuildContext context) => const DVText('hi');
''',
        'lib/pages/about.page.dart': '''
import 'package:flutter/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';

@DVPage(title: 'About')
Widget _aboutPage(BuildContext context) => const DVText('about');
''',
      });

      expect(graph.routes.map((DVGraphRoute r) => r.path), <String>['/', '/about']);
      expect(graph.routes.first.source, startsWith('lib/pages/index.page.dart:'));
    });

    // The Studio routes tab reads this graph, and it listed only files under
    // lib/pages: the account pages the router generates and every route a
    // mounted module contributes were served and never shown.
    test('the generated account pages are routes, where dartvel.auth.pages puts them',
        () async {
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'pubspec.yaml': '''
name: graph_app
dartvel:
  auth:
    pages:
      signUp: /join
      delete: false
''',
      });

      final Map<String, DVGraphRoute> byPath = <String, DVGraphRoute>{
        for (final DVGraphRoute r in graph.routes) r.path: r,
      };
      expect(byPath.keys, containsAll(<String>['/login', '/join', '/account/profile']));
      expect(byPath.keys, isNot(contains('/sign-up')));
      expect(byPath.keys, isNot(contains('/account/delete')));
      expect(byPath['/login']!.page, 'SignInWithEmailAndPasswordPage');
      expect(byPath['/join']!.source, 'pubspec.yaml: dartvel.auth.pages.signUp');
      expect(byPath['/login']!.kind, 'account page');
    });

    test('a mounted module contributes its routes under the mount point',
        () async {
      const String page = """
import 'package:flutter/widgets.dart';

@DVPage(title: 'Notes')
Widget _notesPage(BuildContext context) => const Text('notes');
""";
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'pubspec.yaml': '''
name: graph_app
dartvel:
  auth:
    pages: false
  modules:
    notes:
      source:
        path: modules/notes
      mount: /notes
''',
        'modules/notes/pubspec.yaml': '''
name: notes
dartvel:
  module:
    id: notes
''',
        'modules/notes/lib/pages/index.page.dart': page,
        'modules/notes/lib/pages/view/[id].page.dart': page,
      });

      final List<String> paths =
          graph.routes.map((DVGraphRoute r) => r.path).toList();
      expect(paths, containsAll(<String>['/notes', '/notes/view/:id']));
      final DVGraphRoute view =
          graph.routes.firstWhere((DVGraphRoute r) => r.path == '/notes/view/:id');
      expect(view.source, 'modules/notes/lib/pages/view/[id].page.dart:3');
      expect(view.kind, 'module page');
      expect(view.module, 'notes');
      expect(view.toJson()['module'], 'notes');
    });

    test('a project with no pubspec has only its pages', () async {
      final DartvelProjectGraph graph = await graphFor(<String, String>{});
      expect(graph.routes, isEmpty);
    });

    // Studio's routes tab and the admin dashboard read this graph, and the
    // graph found pages with its own scan: every file under lib/, routed as
    // if it were under lib/pages, function pages only. The router is made by
    // the client generator from dartvel.pagesDir, class pages included, so
    // the two disagreed about which pages the application has.
    test('pages are the ones the generated router serves, from dartvel.pagesDir', () async {
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'pubspec.yaml': 'name: graph_app\ndartvel:\n  pagesDir: lib/screens\n',
        'lib/screens/index.dart': '''
import 'package:flutter/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';

@DVPage(title: 'Home')
Widget _homePage(BuildContext context) => const DVText('hi');
''',
        'lib/screens/(marketing)/pricing.dart': '''
import 'package:flutter/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';

@DVPage(title: 'Pricing')
class PricingPage extends DVClassWidget {
  const PricingPage({super.key});
}
''',
        // Not a page of this application: outside dartvel.pagesDir, so the
        // router has no route for it.
        'lib/widgets/card_preview.dart': '''
import 'package:flutter/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';

@DVPage(title: 'Preview')
Widget _cardPreview(BuildContext context) => const DVText('card');
''',
      });

      // The application's own pages: the ones under dartvel.pagesDir. The
      // account pages Dartvel generates are in the router too and listed
      // separately by the graph, so they are left out here.
      final List<DVGraphRoute> pages = <DVGraphRoute>[
        for (final DVGraphRoute r in graph.routes)
          if (r.source.startsWith('lib/')) r,
      ];
      expect(pages.map((DVGraphRoute r) => r.path), <String>['/', '/pricing']);
      expect(pages.map((DVGraphRoute r) => r.page), <String>['homePage', 'PricingPage']);
      expect(pages.last.source, 'lib/screens/(marketing)/pricing.dart:4');
      expect(graph.routes.map((DVGraphRoute r) => r.path), isNot(contains('/card-preview')));
    });
  });

  group('backend functions', () {
    test('an unannotated file is still a served endpoint', () async {
      // Backend functions are file-based: a file under backend/functions is a
      // route whether or not it carries @DVBackendFunction. Counting only the
      // annotated ones told a reader the example served 2 endpoints when it
      // served 19, which is the kind of wrong answer that still looks right.
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'lib/backend/functions/hello.get.dart': '''
Future<String> handler() async => 'hi';
''',
        'lib/backend/functions/db/todos.post.dart': '''
Future<String> handler() async => 'made';
''',
      });

      expect(
        graph.functions.map((DVGraphFunction f) => '${f.method} ${f.path}'),
        <String>['POST /db/todos', 'GET /hello'],
      );
    });

    test('a file with no method suffix defaults to POST, as the router does',
        () async {
      // The generator defaults an unrecognised or absent suffix to POST. A
      // graph that said GET would describe a route nothing serves.
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'lib/backend/functions/notify_owner.dart': '''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<Object?> _notifyOwner(Object? email) async => email;
''',
      });

      expect(graph.functions.single.method, 'POST');
      expect(graph.functions.single.path, '/notify_owner');
    });

    test('a function is named and located', () async {
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'lib/backend/functions/createorder.post.dart': '''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<String> _createOrder(String sku) async => sku;
''',
      });

      expect(graph.functions.map((DVGraphFunction f) => f.name),
          <String>['createOrder']);
      expect(graph.functions.single.method, 'POST');
      expect(graph.functions.single.path, '/createorder');
    });
  });

  group('jobs', () {
    test('a job carries its queue', () async {
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'lib/jobs/jobs.dart': '''
import 'package:dartvel_core/dartvel.dart';

@DVJob(queue: 'mail')
class _SendWelcome {
  final String userId;

  const _SendWelcome({required this.userId});
}
''',
      });

      expect(graph.jobs.map((DVGraphJob j) => j.name), <String>['SendWelcome']);
      expect(graph.jobs.single.queue, 'mail');
    });
  });

  test('the graph is ordered, so two builds of one project diff cleanly',
      () async {
    final Map<String, String> files = <String, String>{
      'lib/models/zebra.dart': '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Zebra {
  final String id;
  const _Zebra({required this.id});
}
''',
      'lib/models/apple.dart': '''
import 'package:dartvel_core/dartvel.dart';

@DVModel()
class _Apple {
  final String id;
  const _Apple({required this.id});
}
''',
    };

    final DartvelProjectGraph first = await graphFor(files);
    final DartvelProjectGraph second = await graphFor(files);

    expect(first.models.map((DVGraphModel m) => m.name), <String>['Apple', 'Zebra']);
    expect(jsonEncode(first.toJson()), jsonEncode(second.toJson()));
  });

  group('platforms', () {
    test('carries the web document settings, each snippet file\'s text and every HTML file under html/', () async {
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'pubspec.yaml': 'name: graph_app\ndartvel:\n  platforms:\n    web:\n      document:\n'
            '        head:\n          - file: html/head.html\n        bodyEnd:\n          - html: <script>x()</script>\n',
        'html/head.html': '<meta name="a" content="1">',
        'html/spare.html': '<p>spare</p>',
        'web/index.html': '<html></html>',
      });
      final Map<String, Object?> platforms = graph.toJson()['platforms']! as Map<String, Object?>;
      expect(platforms['source'], 'pubspec');
      expect(jsonDecode(jsonEncode(platforms['web'])), <String, Object?>{
        'document': <String, Object?>{
          'head': <Object?>[<String, Object?>{'file': 'html/head.html'}],
          'bodyEnd': <Object?>[<String, Object?>{'html': '<script>x()</script>'}],
        },
      });
      expect(platforms['files'], <String, Object?>{'html/head.html': '<meta name="a" content="1">'});
      expect(platforms['webFiles'], <String>['html/head.html', 'html/spare.html']);
    });

    test('the older home, dartvel.web, is read too', () async {
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'pubspec.yaml': 'name: graph_app\ndartvel:\n  web:\n    document:\n      head:\n        - html: <meta name="b" content="2">\n',
      });
      final Map<String, Object?> platforms = graph.toJson()['platforms']! as Map<String, Object?>;
      expect('${platforms['web']}', contains('name="b"'));
    });

    test('carries the app icon as each platform shows it, for Studio\'s App icon screen', () async {
      final Directory root = await Directory.systemTemp.createTemp('dartvel_graph_icon_');
      addTearDown(() => root.deleteSync(recursive: true));
      File(p.join(root.path, 'pubspec.yaml'))
          .writeAsStringSync('name: graph_app\ndartvel:\n  icon:\n    background: "#0b7a75"\n');
      final DVRgbaImage art = DVRgbaImage(32, 32);
      for (var i = 0; i < art.pixels.length; i += 4) {
        art.pixels[i] = 200;
        art.pixels[i + 3] = 255;
      }
      File(p.join(root.path, 'assets', 'icon.png'))
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(dvPngEncode(art));
      final DartvelProjectGraph graph = await DartvelProjectGraph.build(root: root.path, pkgName: 'graph_app');
      final Map<String, Object?> platforms = graph.toJson()['platforms']! as Map<String, Object?>;
      final Map<String, Object?> icon = (platforms['icon']! as Map).cast<String, Object?>();
      expect((icon['config']! as Map)['background'], '#0b7a75');
      expect((icon['config']! as Map)['image'], 'assets/icon.png');
      final List<Object?> previews = icon['previews']! as List<Object?>;
      expect(previews.map((Object? e) => (e! as Map)['id']), contains('android-round'));
      // Plain JSON all the way down: the graph is written as a file.
      expect(jsonDecode(jsonEncode(icon)), isA<Map<String, Object?>>());
    });

    test('a project with no icon shows the Dartvel icon it ships, and names no image', () async {
      // Since #562 an app that sets no icon ships the Dartvel logo on every
      // platform, so Studio's App icon screen previews that logo (what the
      // build will draw), while the settings it edits still name no image of
      // the project's own.
      final DartvelProjectGraph graph = await graphFor(<String, String>{
        'pubspec.yaml': 'name: graph_app\ndartvel:\n  pwa:\n    name: Shop\n',
      });
      final Map<String, Object?> platforms = graph.toJson()['platforms']! as Map<String, Object?>;
      final Map<String, Object?> icon = (platforms['icon']! as Map).cast<String, Object?>();
      expect((icon['config']! as Map).containsKey('image'), isFalse);
      final List<Object?> previews = icon['previews']! as List<Object?>;
      expect(previews.map((Object? e) => (e! as Map)['id']), contains('android-round'));
    });
  });
}
