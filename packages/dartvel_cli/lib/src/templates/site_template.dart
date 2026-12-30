/// `dartvel create --template site`: a website made of the first-party
/// content modules, in the application's own theme.
///
/// The ordinary scaffold is written first; this then mounts the content
/// modules (from the catalogue, so it never names one `dartvel add` would
/// not), and replaces the home page with one that leads to them and adds a
/// layout whose menu is whatever the mounted modules contribute -- a module
/// switched off in Studio leaves the menu by itself -- plus the account
/// pages. It is meant to be edited: every word on it is the site owner's to
/// change.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../modules/first_party.dart';

/// The `--template` values `dartvel create` takes, in the order the
/// interactive question lists them.
const List<String> dvCreateTemplates = <String>['app', 'site', 'blank'];

/// What `dartvel create` starts from when nobody chose: a run with no
/// terminal, or Enter at the question.
const String dvDefaultCreateTemplate = 'app';

/// One line per template, for `--help` and the interactive question.
const Map<String, String> dvCreateTemplateHelp = <String, String>{
  'app': 'One page to build from, with a sample backend function.',
  'site': 'A website: the blog, gallery, contact form and comments modules mounted, a home page, a menu and the account pages, in the app theme.',
  'blank': 'A page with only its title: no sample text, page states or backend functions.',
};

/// The template `dartvel create` uses: [given] when the line names one;
/// otherwise, when [ask] is there (an interactive terminal), the answer to a
/// question listing every template, by number or name, Enter for the
/// default; otherwise [dvDefaultCreateTemplate].
String dvChooseCreateTemplate({String? given, String? Function(String question)? ask}) {
  if (given != null && given.trim().isNotEmpty) return given.trim();
  if (ask == null) return dvDefaultCreateTemplate;
  final StringBuffer question = StringBuffer('What should the project start from?\n');
  for (var index = 0; index < dvCreateTemplates.length; index++) {
    final String name = dvCreateTemplates[index];
    question.writeln('  ${index + 1}. $name${name == dvDefaultCreateTemplate ? ' (default)' : ''}: ${dvCreateTemplateHelp[name]}');
  }
  question.write('Template [1-${dvCreateTemplates.length}, Enter for $dvDefaultCreateTemplate]: ');
  for (var attempt = 0; attempt < 5; attempt++) {
    final String? answer = ask(question.toString());
    if (answer == null) return dvDefaultCreateTemplate;
    final String choice = answer.trim().toLowerCase();
    if (choice.isEmpty) return dvDefaultCreateTemplate;
    final int? number = int.tryParse(choice);
    if (number != null && number >= 1 && number <= dvCreateTemplates.length) return dvCreateTemplates[number - 1];
    if (dvCreateTemplates.contains(choice)) return choice;
  }
  return dvDefaultCreateTemplate;
}

/// The home page of `dartvel create --template blank`: the page's title as
/// its one heading, and nothing else. Not an empty body: a page with nothing
/// on it is refused by the build, since a crawler, a link preview and a
/// reader with scripting off would all get nothing.
String dvBlankHomePage(String title) => '''import 'package:flutter/widgets.dart';
import '../dartvel_client/dartvel_client.dart';

@DVPage(title: ${_dartString(title)})
Widget _indexPage(BuildContext context) => DVBox.list(<Widget>[
      DVText(${_dartString(title)}).modifier(const DVModifier().semanticHeading(1).fontSize(32).fontWeight(.w700)),
    ]).modifier(const DVModifier().padding(24));
''';

/// [package] as a page title: `my_site` is `My site`.
String dvReadableProjectName(String package) => _readable(package);

/// The content modules the site template mounts, by catalogue name, in the
/// order the menu lists them. Only those the catalogue has are mounted.
const List<String> dvSiteTemplateWanted = <String>['blog', 'gallery', 'contact', 'comments'];

/// [dvSiteTemplateWanted] less any the catalogue does not have yet.
List<String> get dvSiteTemplateModules => <String>[
      for (final String name in dvSiteTemplateWanted)
        if (dvFirstPartyModule(name) != null) name,
    ];

/// Applies the site template to the scaffold at [root].
///
/// [version] is the constraint each module is added at (`^version`), the
/// CLI's own, since first-party modules are released with it. [modulesDir]
/// is the repository's `modules/` folder when the CLI runs from a source
/// checkout: the modules are then path dependencies, overridden like the
/// framework's packages. Safe to run twice.
void dvApplySiteTemplate(String root, {required String version, String? modulesDir}) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  String text = pubspec.readAsStringSync();
  final Object? doc = loadYaml(text);
  final Map<Object?, Object?> dependencies =
      doc is Map && doc['dependencies'] is Map ? doc['dependencies'] as Map<Object?, Object?> : const <Object?, Object?>{};
  final Map<Object?, Object?> mounted = doc is Map && doc['dartvel'] is Map && (doc['dartvel'] as Map)['modules'] is Map
      ? (doc['dartvel'] as Map)['modules'] as Map<Object?, Object?>
      : const <Object?, Object?>{};

  final StringBuffer deps = StringBuffer();
  final StringBuffer overrides = StringBuffer();
  final StringBuffer mounts = StringBuffer();
  for (final String name in dvSiteTemplateModules) {
    final DVFirstPartyModule module = dvFirstPartyModule(name)!;
    if (!dependencies.containsKey(module.package)) {
      deps.write(modulesDir == null
          ? '  ${module.package}: ^$version\n'
          : '  ${module.package}:\n    path: ${p.join(modulesDir, module.package)}\n');
      if (modulesDir != null) {
        overrides.write('  ${module.package}:\n    path: ${p.join(modulesDir, module.package)}\n');
      }
    }
    if (!mounted.containsKey(module.id)) {
      mounts
        ..write('    ${module.id}:\n')
        ..write('      package: ${module.package}\n');
      if (module.mount != null) mounts.write('      mount: ${module.mount}\n');
    }
  }

  if (deps.isNotEmpty) text = _after(text, RegExp(r'^dependencies:[ \t]*\n', multiLine: true), deps.toString());
  if (overrides.isNotEmpty) {
    final RegExp key = RegExp(r'^dependency_overrides:[ \t]*\n', multiLine: true);
    text = key.hasMatch(text) ? _after(text, key, overrides.toString()) : '${text.trimRight()}\n\ndependency_overrides:\n$overrides';
  }
  if (mounts.isNotEmpty) {
    final RegExp modulesKey = RegExp(r'^  modules:[ \t]*\n', multiLine: true);
    text = modulesKey.hasMatch(text)
        ? _after(text, modulesKey, mounts.toString())
        : _after(text, RegExp(r'^dartvel:[ \t]*\n', multiLine: true), '  modules:\n$mounts');
  }
  // The site is edited in Studio, so a release build carries it.
  final bool hasAdmin = doc is Map && doc['dartvel'] is Map && (doc['dartvel'] as Map).containsKey('admin');
  if (!hasAdmin) text = _after(text, RegExp(r'^dartvel:[ \t]*\n', multiLine: true), '  admin:\n    enabled: true\n');
  pubspec.writeAsStringSync(text);

  final Object? name = doc is Map ? doc['name'] : null;
  final String title = _readable('${name ?? 'My site'}');
  File(p.join(root, 'lib', 'pages', 'index.dart'))
    ..createSync(recursive: true)
    ..writeAsStringSync(dvSiteHomePage(title));
  File(p.join(root, 'lib', 'pages', '_layout.dart')).writeAsStringSync(dvSiteLayout(title));
}

String _after(String text, RegExp key, String insert) {
  final RegExpMatch? match = key.firstMatch(text);
  if (match == null) return text;
  return '${text.substring(0, match.end)}$insert${text.substring(match.end)}';
}

/// `my_site` as `My site`.
String _readable(String package) {
  final String words = package.replaceAll(RegExp(r'[_\-]+'), ' ').trim();
  if (words.isEmpty) return 'My site';
  return '${words[0].toUpperCase()}${words.substring(1)}';
}

String _dartString(String text) => "'${text.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";

/// The home page: the site's name, what it is, and a card for each section
/// the mounted modules contribute to the menu.
String dvSiteHomePage(String title) => '''import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme, ColorScheme;

import '../dartvel_client/dartvel_client.dart';

/// The site's name. Change it here and in pubspec.yaml (dartvel.seo.siteName).
const String siteName = ${_dartString(title)};

/// One line about the site, under its name. Make it yours.
const String siteIntro = 'Stories, photos and news from \$siteName, and a way to get in touch.';

@DVPage(title: siteName, description: siteIntro)
Widget _indexPage(BuildContext context) {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  final List<DVModuleLink> sections = DV.Modules.watch(context, DVModuleSlots.navigation);
  return DVBox(
    DVBox.list(<Widget>[
      DVBox.list(<Widget>[
        const DVText(siteName).modifier(const DVModifier().semanticHeading(1).fontSize(44).fontWeight(.w800).lineHeight(1.1).color(scheme.onSurface)),
        const DVText(siteIntro).modifier(const DVModifier().fontSize(20).lineHeight(1.5).color(scheme.onSurfaceVariant)),
      ], spacing: 16),
      DVBox.wrap(<Widget>[
        for (final DVModuleLink section in sections)
          DVNavLink(
            to: section.target,
            padding: .zero,
            // One link, named by its section and what it holds.
            semanticLabel: section.description == null ? section.label : '\${section.label}: \${section.description}',
            child: DVBox.list(<Widget>[
              DVText(section.label).modifier(const DVModifier().semanticHeading(2).fontSize(22).fontWeight(.w700).color(scheme.primary)),
              if (section.description != null)
                DVText(section.description!).modifier(const DVModifier().fontSize(16).lineHeight(1.4).color(scheme.onSurfaceVariant)),
            ], spacing: 8).modifier(const DVModifier().width(300).padding(24).backgroundColor(scheme.surfaceContainerHighest).rounded(16)),
          ),
      ], spacing: 16),
    ], spacing: 48).modifier(const DVModifier().maxWidth(1040).width(double.infinity)),
  ).modifier(const DVModifier().paddingSymmetric(horizontal: 16, vertical: 48).align(Alignment.topCenter));
}
''';

/// The layout every page sits in: the site's name, the sections the mounted
/// modules contribute, the account pages, and a footer.
String dvSiteLayout(String title) => '''import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme, ColorScheme;

import '../dartvel_client/dartvel_client.dart';
import 'index.dart' show siteName;

/// The header and footer around every page. The menu lists what each mounted
/// module adds to DVModuleSlots.navigation, so switching a module off in
/// Studio takes its link away with nothing to edit here.
class const Layout({super.key, required super.child}) extends DartvelLayout {
  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<DVModuleLink> sections = DV.Modules.watch(context, DVModuleSlots.navigation);
    final bool signedIn = DV.Session.watch(context) != null;
    final List<DVAccountPageEntry> account = DVAccountPages.visible(dartvelAccountPages, signedIn: signedIn)
        .where((DVAccountPageEntry entry) => entry.page == DVAccountPage.signIn || entry.page == DVAccountPage.profile)
        .toList();
    Widget link(String label, DVRouteTarget to, {bool strong = false}) => DVNavLink(
          to: to,
          child: DVText(label).modifier(const DVModifier().fontSize(strong ? 20 : 16).fontWeight(strong ? .w800 : .w500).color(strong ? scheme.onSurface : scheme.primary)),
        );
    return DVBox.list(<Widget>[
      DVBox(
        DVBox.wrap(<Widget>[
          link(siteName, DVRoutes.index, strong: true),
          DVBox.wrap(<Widget>[
            for (final DVModuleLink section in sections) link(section.label, section.target),
            for (final DVAccountPageEntry entry in account) link(entry.label, entry.target),
          ], spacing: 16),
        ], spacing: 24, align: .spaceBetween, crossAlign: .center).modifier(const DVModifier().maxWidth(1040).width(double.infinity)),
      ).modifier(const DVModifier().paddingSymmetric(horizontal: 16, vertical: 12).backgroundColor(scheme.surfaceContainerLow).width(double.infinity).align(Alignment.center)),
      Expanded(child: child),
      DVBox(
        // The copyright line, as a link: its holder, address and name are
        // dartvel.copyright in pubspec.yaml (by default the app's name and its
        // home page).
        DVCopyrightLink(
          holder: DartvelConfig.copyrightHolder,
          url: DartvelConfig.copyrightUrl,
          label: DartvelConfig.copyrightLabel,
          style: DVModifier().fontSize(14).color(scheme.onSurfaceVariant),
        ),
      ).modifier(const DVModifier().paddingSymmetric(horizontal: 16, vertical: 24).centered()),
    ]);
  }
}
''';
