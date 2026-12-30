// `dartvel create --template site`: the ordinary scaffold, then the content
// modules mounted and a home page and layout that lead to them, in the app's
// own theme. The modules are the catalogue's, so the template can never name
// one that `dartvel add` would not.
import 'dart:io';

import 'package:dartvel_cli/dartvel_impl.dart' show dartvelCommandRunner;
import 'package:dartvel_cli/src/modules/first_party.dart';
import 'package:dartvel_cli/src/templates/site_template.dart';
import 'package:dartvel_cli/src/templates/project_templates.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Directory _scaffold() {
  final Directory root = Directory.systemTemp.createTempSync('dv_site_template_');
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(ProjectTemplates.pubspecTemplate(name: 'my_site', org: 'com.acme'));
  File(p.join(root.path, 'lib', 'pages', 'index.dart'))
    ..createSync(recursive: true)
    ..writeAsStringSync(ProjectTemplates.indexPageTemplate);
  return root;
}

void main() {
  test('create takes --template, and app is the default', () {
    final create = dartvelCommandRunner().commands['create']!;
    expect(create.argParser.options.keys, contains('template'));
    // No parser default, so an interactive run can tell nobody chose and
    // ask; with no terminal the choice is still app.
    expect(dvChooseCreateTemplate(given: null, ask: null), 'app');
    expect(create.argParser.options['template']!.help, contains('app when there is none'));
    expect(create.argParser.options['template']!.allowed, containsAll(<String>['app', 'site']));
  });

  test('every content module the template mounts is in the catalogue', () {
    for (final String name in dvSiteTemplateModules) {
      expect(dvFirstPartyModule(name), isNotNull, reason: name);
    }
    expect(dvSiteTemplateModules, contains('blog'));
  });

  test('the site template adds each module as a dependency and mounts it where the catalogue says', () {
    final Directory root = _scaffold();
    addTearDown(() => root.deleteSync(recursive: true));

    dvApplySiteTemplate(root.path, version: '9.9.9');

    final YamlMap doc = loadYaml(File(p.join(root.path, 'pubspec.yaml')).readAsStringSync()) as YamlMap;
    for (final String name in dvSiteTemplateModules) {
      final DVFirstPartyModule module = dvFirstPartyModule(name)!;
      expect(doc['dependencies'][module.package], '^9.9.9', reason: module.package);
      final YamlMap mount = doc['dartvel']['modules'][module.id] as YamlMap;
      expect(mount['package'], module.package);
      if (module.mount != null) expect(mount['mount'], module.mount);
    }
    // The site is edited in Studio, so a release build carries it.
    expect(doc['dartvel']['admin']['enabled'], isTrue);
    // What the scaffold wrote is still there.
    expect(doc['dartvel']['app']['id'], 'com.acme.my_site');
  });

  test('from a source checkout the modules are path dependencies, overridden like the framework', () {
    final Directory root = _scaffold();
    addTearDown(() => root.deleteSync(recursive: true));

    dvApplySiteTemplate(root.path, version: '9.9.9', modulesDir: '/src/dartvel/modules');

    final YamlMap doc = loadYaml(File(p.join(root.path, 'pubspec.yaml')).readAsStringSync()) as YamlMap;
    expect(doc['dependencies']['dartvel_blog']['path'], '/src/dartvel/modules/dartvel_blog');
    expect(doc['dependency_overrides']['dartvel_blog']['path'], '/src/dartvel/modules/dartvel_blog');
  });

  test('the home page and the layout replace the plain scaffold page, and link the modules generically', () {
    final Directory root = _scaffold();
    addTearDown(() => root.deleteSync(recursive: true));

    dvApplySiteTemplate(root.path, version: '9.9.9');

    final String home = File(p.join(root.path, 'lib', 'pages', 'index.dart')).readAsStringSync();
    expect(home, isNot(ProjectTemplates.indexPageTemplate));
    expect(home, contains('@DVPage('));
    // The scaffold's index.loading.dart and index.error.dart name
    // IndexPageLoading and IndexPageError: the page function has to be the
    // one they belong to, or the router names classes that do not exist.
    expect(home, contains('Widget _indexPage(BuildContext context)'));
    // Its words are the site's, never a template's filler.
    expect(home, isNot(contains('Lorem')));
    // fill() is only for a direct child of a list or row; inside a plain
    // DVBox it throws at runtime and the build captures an empty page.
    expect(home, isNot(contains('.fill()')));
    // Each card is one link named by its section, with the description when
    // there is one: a link holding only a heading had no name of its own
    // (the build's capture refused /gallery/ and /contact/, 29 Dec 2026).
    expect(home, contains('semanticLabel: section.description == null ? section.label : '));
    final String layout = File(p.join(root.path, 'lib', 'pages', '_layout.dart')).readAsStringSync();
    // The menu is whatever the mounted modules contribute: a module switched
    // off in Studio leaves it, none is written out by name.
    expect(layout, contains('DV.Modules.watch(context, DVModuleSlots.navigation)'));
    expect(layout, isNot(contains('.fill()')));
    // Account pages, typed.
    expect(layout, contains('DVRoutes.'));
    expect(layout, isNot(contains("DVRouteTarget('/")));
  });

  test('applying it twice changes nothing more', () {
    final Directory root = _scaffold();
    addTearDown(() => root.deleteSync(recursive: true));
    dvApplySiteTemplate(root.path, version: '9.9.9');
    final String once = File(p.join(root.path, 'pubspec.yaml')).readAsStringSync();
    dvApplySiteTemplate(root.path, version: '9.9.9');
    expect(File(p.join(root.path, 'pubspec.yaml')).readAsStringSync(), once);
  });

  test('the footer\'s copyright is a link whose holder and address come from dartvel.copyright', () {
    // Owner, 30 Dec 2026: the copyright line is a real link, and its holder
    // and address are the project's configuration, not words typed into the
    // layout (the template wrote "© <year> <site name>" as plain text).
    final String layout = dvSiteLayout('My Site');
    expect(layout, contains('DVCopyrightLink('));
    expect(layout, contains('holder: DartvelConfig.copyrightHolder'));
    expect(layout, contains('url: DartvelConfig.copyrightUrl'));
    expect(layout, contains('label: DartvelConfig.copyrightLabel'));
    expect(layout, isNot(contains('©')));
  });
}
