/// Modules mounted into a parent application, at build time.
///
/// A module is a complete Dartvel application: its own pages, its own route
/// base, runnable on its own. Mounted, its routes move under the mount
/// point -- the standalone `/products/:id` becomes `/store/products/:id` --
/// and the parent's route index, sitemap, static generation and server
/// rendering all have to know about them, which is what the specification
/// means by a module contributing its routes.
///
/// Read from the declaration and from the module's own project, never from
/// anything the module hard-codes: a module that knew its mount point could
/// not be mounted twice, or anywhere else.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:io' as io show Platform;

import 'package:dartvel_core/dartvel.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../generators/page_names.dart';
import '../generators/route_utils.dart';
import '../module_trust/module_trust.dart' show dvResolvePackageRoot;

/// How a mounted module is built and deployed.
enum DVModuleDeployment {
  /// Compiled into the parent artifact, keeping its namespace.
  embedded,

  /// Pages in the parent; the module's backend deploys as its own service.
  splitBackend,

  /// Built and deployed independently, mounted into the parent's routes.
  federated,

  /// Models, functions and jobs but no pages.
  backendOnly,
}

/// One of a module's pages, where it answers standalone and where it
/// answers once mounted.
class DVModuleRoute {
  const DVModuleRoute({
    required this.standalone,
    required this.mounted,
    required this.import,
    required this.file,
    required this.widget,
    this.pattern = '',
  });

  /// The route the module serves this page at on its own.
  final String standalone;

  /// The route the parent serves it at.
  final String mounted;

  /// The page's library, as the parent imports it.
  final String import;

  /// The page file, relative to the module's project.
  final String file;

  /// The class the module's own generator made for this page, which is what
  /// the parent's router builds.
  final String widget;

  /// The route the module's own generator gives this page, which is what its
  /// `dartvelModulePage` answers to. Empty for a route read from a manifest.
  final String pattern;
}

/// A module the parent mounts.
class DVModuleMount {
  const DVModuleMount({
    required this.id,
    required this.packageName,
    required this.mount,
    required this.sourcePath,
    required this.deployment,
    required this.routes,
    this.assets = const <String, String>{},
    this.name,
    this.version,
    this.routeBase = '/',
    this.inSitemap = true,
    this.location,
    this.backend,
    this.requires = const <String>[],
    this.mounted = true,
    this.exportedGlobals = const <String>[],
    this.declaredRoutes = const <DVModuleRoute>[],
    this.exportsPages = true,
    this.exportsFunctions = true,
    this.exportedModels = const <String>[],
    this.inheritedGlobals = const <String>[],
    this.shell = 'inherit',
    this.auth = 'inherit',
    this.theme = 'inherit',
    this.data = 'shared',
    this.problems = const <String>[],
    this.fromPackage = false,
    this.kind,
    this.surface,
    this.http,
    this.csp = const <String, List<String>>{},
    this.start,
    this.config = const <String, Object?>{},
    this.dependsOn = const <String>[],
    this.isRequired = false,
    this.description,
    this.hooks = const <String, String>{},
    this.settings = const <String, Object?>{},
    this.enabledByDefault = true,
    this.ownedTables = const <DVModuleOwnedTable>[],
    this.ui,
  });

  /// A top-level function in the module's `ui.dart` library,
  /// `dartvel.module.ui`, called with the registered module in the client
  /// only. Where a module adds Flutter things -- menu links, dashboard cards
  /// -- which its main library cannot, since the server loads that too.
  final String? ui;

  /// The modules this one needs, by id: `dartvel.module.dependsOn`. The
  /// registry refuses to switch this one on while any of them is off, and
  /// refuses to switch them off while this one is on.
  final List<String> dependsOn;

  /// Whether the application cannot run without this module:
  /// `dartvel.module.required`. It can be neither disabled nor removed.
  final bool isRequired;

  /// What the module does, for Studio's Modules screen.
  final String? description;

  /// The module's lifecycle hooks, `dartvel.module.hooks`: an event
  /// (install, enable, disable, uninstall, upgrade) to a top-level function
  /// in the module's main library.
  final Map<String, String> hooks;

  /// The settings the module declares, `dartvel.module.settings`, kept as
  /// declared: the runtime reads types, defaults and labels from them.
  final Map<String, Object?> settings;

  /// Whether a fresh install switches the module on:
  /// `dartvel.modules.<id>.enabled` in the parent, true unless it says false.
  final bool enabledByDefault;

  /// The tables the module's data models own, emptied when the module is
  /// uninstalled. Read from the module's generated schema.
  final List<DVModuleOwnedTable> ownedTables;

  /// The origins the module's third-party scripts need, by
  /// Content-Security-Policy directive, from `dartvel.module.csp` in the
  /// module's own pubspec.
  ///
  /// Added to the page policy the application declares
  /// (`dartvel.security.pageCsp`), so mounting a module that loads an
  /// analytics tag does not also mean editing a policy by hand. Origins
  /// only: a module cannot ask for `'unsafe-inline'`.
  final Map<String, List<String>> csp;

  /// A top-level function in the module's main library, from
  /// `dartvel.module.start`, called with the registered `DVModule` in the
  /// client and in the server.
  ///
  /// For a module that has to begin something -- listening for page views,
  /// subscribing to another module's topic -- without the application
  /// remembering to call it.
  final String? start;

  /// The settings the application gives the module where it mounts it:
  /// `dartvel.modules.<id>.config`. They reach `DV.Modules.<id>.config`.
  ///
  /// Compiled into the client, so never a secret: a module reads those from
  /// the server's environment.
  final Map<String, Object?> config;

  /// Whether the module is mounted as a dependency (`package:`) rather than
  /// from a source path beside the parent.
  ///
  /// A dependency's project is wherever pub resolved it -- the pub cache, for
  /// a published module -- so it ships its own generated client and the
  /// parent does not generate into it.
  final bool fromPackage;

  /// The id the parent knows it by: `DV.Modules.<id>`.
  final String id;

  /// The module project's package, which is how its pages are imported.
  final String packageName;

  /// Where the parent serves it, with no trailing slash (`/` at the root).
  final String mount;

  /// Where the module's project is, relative to the parent.
  final String sourcePath;

  final DVModuleDeployment deployment;

  /// Its pages, rebased under [mount].
  final List<DVModuleRoute> routes;

  /// What the module declares as assets, each mapped to the path the parent
  /// must ask for.
  ///
  /// Flutter serves another package's asset under `packages/<name>/`, so the
  /// path a module uses standing alone is not the path that finds it once it
  /// is mounted; a module that hard-coded either would be wrong in the other
  /// place.
  final Map<String, String> assets;

  /// The module's generated client, which is where its pages are.
  String get clientImport => 'package:$packageName/dartvel_client/dartvel_client.dart';

  final String? name;
  final String? version;

  /// The base the module serves its own pages under when it runs alone,
  /// taken off before the mount goes on: a module answering at
  /// `/shop/products` alone answers at `/store/products` mounted, not at
  /// `/store/shop/products`.
  final String routeBase;

  /// Whether the parent's sitemap lists this module's pages.
  final bool inSitemap;

  /// Where a federated module answers from, out of its verified manifest.
  ///
  /// Null for a module the parent builds itself, which answers from the
  /// parent.
  final String? location;

  /// Whether the parent compiles this module's pages into its own artifact.
  ///
  /// False for a federated module. Its source may be sitting beside the
  /// parent and it is not what will answer: the deployed module is, and
  /// building a second copy from source would work right up until the two
  /// versions differed, which is the point at which nobody would think to
  /// look at the build.
  bool get compiledIntoParent => deployment != DVModuleDeployment.federated;

  /// Where this module's backend functions answer, when they are not the
  /// parent's: the `backend` a split-backend module declares.
  final String? backend;

  /// What the module needs the target to be able to do.
  ///
  /// `dartvel.modules.<id>.requires` for a module built from source, and the
  /// verified manifest's capabilities for a federated one -- which says the
  /// same thing about a module the parent did not build.
  final List<String> requires;

  /// Whether the parent could honour the declaration at all.
  ///
  /// False when there is no project at the source path, or when a federated
  /// module's manifest is missing or will not verify. Distinct from having
  /// no routes: a backend-only module has none by design and is mounted.
  /// The declaration said to mount this, and a build that could not must
  /// say so rather than shipping an application without the section.
  final bool mounted;

  /// The globals the module shares, from `dartvel.module.globals.export` in
  /// its own pubspec.
  ///
  /// Empty by default, which is the specification's default: module globals
  /// are isolated and sharing is written down. The parent reads this rather
  /// than deciding for itself what a module exposes -- what a module keeps
  /// private is the module's to say.
  final List<String> exportedGlobals;

  /// Every page route the module has, whether or not it shares them.
  ///
  /// [routes] is what the parent takes; this is what exists. The inspector
  /// wants the second, and everything that builds an application wants the
  /// first -- which is why the shared set is the plainly named one. A
  /// consumer that reaches for `routes` without knowing this block exists
  /// gets the right answer, and the wrong default here is exactly how the
  /// declaration came to be ignored.
  final List<DVModuleRoute> declaredRoutes;

  /// Whether the module's pages join the parent's route index, from
  /// `dartvel.module.exports.pages` in its own pubspec.
  ///
  /// True by default, which is what a module with no exports block already
  /// does and what every existing one relies on. A block nobody wrote must
  /// not start withholding anything.
  final bool exportsPages;

  /// Whether the module's backend functions join the parent's router, from
  /// `dartvel.module.exports.functions`.
  final bool exportsFunctions;

  /// The models the module offers the parent by name, from
  /// `dartvel.module.exports.models`.
  ///
  /// This governs which types the parent may name, not which tables the
  /// migration creates. A module compiled into a parent runs its own code
  /// against its own tables, so a migration that skipped them would break the
  /// module to tidy the parent's schema -- the block describes a public
  /// surface, not storage.
  final List<String> exportedModels;

  /// The application globals the module may read, from
  /// `dartvel.modules.<id>.globals.inherit` in this project's pubspec.
  ///
  /// The other direction, and the parent's to decide: it is handing its own
  /// state down.
  final List<String> inheritedGlobals;

  /// How much of the parent's shell the module's pages sit inside:
  /// `inherit`, `extend`, `override` or `none`.
  final String shell;

  /// Where the module's sessions come from: `inherit` (the parent's
  /// DV.Auth), `independent`, `federated` (an identity exchanged between
  /// deployments) or `public`.
  final String auth;

  /// `inherit`, `extend`, `override` or `isolated`.
  final String theme;

  /// `shared`, `schema-isolated`, `database-isolated` or `remote`.
  final String data;

  /// What is wrong with the declaration, reported rather than thrown: a
  /// build says what it could not mount and carries on with the rest.
  final List<String> problems;

  /// What generated this module, from `dartvel.module.kind`, or null for a
  /// module somebody wrote.
  ///
  /// `describedApi` today. It is here rather than inferred because a
  /// generated module is an ordinary Dart package and nothing about it on
  /// disk says it was generated.
  final String? kind;

  /// The class a module generated from a foreign source is reached as, from
  /// `dartvel.module.surface`: `DV.Modules.<id>` is an instance of it.
  final String? surface;

  /// The module's own `dartvel.http` block.
  ///
  /// A module generated from an OpenAPI document or a GraphQL schema carries
  /// the host its calls go to, and the parent's build installs it: a host
  /// nobody declared is DV-HTTP-001 on the module's first request, which is
  /// every request it makes.
  final Map<Object?, Object?>? http;
}

/// The routes a federated module answers, and the address that answers them.
///
/// A federated module is deployed elsewhere and serves its own HTML, so the
/// parent generates no page for these paths and they are absent from the
/// router source its route index and sitemap are built from. They belong in
/// both all the same, which needs the pairing this returns: the path the
/// parent lists, and where a reader asking for it is sent.
Map<String, String> dvFederatedRoutes(String root) =>
    _federatedRoutes(root, sitemapOnly: false);

/// The federated routes the parent's sitemap lists.
///
/// `sitemap: include|exclude` on a mount was parsed, reached
/// [DVModuleMount.inSitemap] and was written into the generated route index
/// -- and the sitemap writer never asked, so every route of a module mounted
/// with `sitemap: exclude` was published anyway.
///
/// A sitemap is the file written to be read by people who were not invited,
/// and a module kept out of it is usually kept out for that reason: a staff
/// tool, a partner portal, a documentation site that is not ready.
///
/// Separate from [dvFederatedRoutes] rather than a filter inside it, because
/// the two callers want different answers. The web server's manifest needs
/// every federated route whatever the sitemap says -- the exclusion is about
/// being advertised, not about being reachable, and dropping the redirect
/// would make a link somebody already has stop working.
Map<String, String> dvFederatedSitemapRoutes(String root) =>
    _federatedRoutes(root, sitemapOnly: true);

Map<String, String> _federatedRoutes(
  String root, {
  required bool sitemapOnly,
}) {
  final Map<String, String> answered = <String, String>{};
  for (final DVModuleMount mount in dvDiscoverModuleMounts(root)) {
    final String? location = mount.location;
    if (location == null || !mount.mounted || mount.compiledIntoParent) continue;
    if (sitemapOnly && !mount.inSitemap) continue;
    final String base = location.replaceAll(RegExp(r'/+$'), '');
    for (final DVModuleRoute route in mount.routes) {
      final String own = route.standalone == '/' ? '' : route.standalone;
      answered[route.mounted] = '$base$own';
    }
  }
  return answered;
}

/// The modules the project at [root] mounts.
List<DVModuleMount> dvDiscoverModuleMounts(String root) {
  final Object? section = _dartvelSection(root)['modules'];
  if (section is! Map) return const <DVModuleMount>[];

  final List<DVModuleMount> mounts = <DVModuleMount>[];
  section.forEach((Object? rawId, Object? rawBody) {
    final String id = '$rawId';
    final Map<Object?, Object?> body = rawBody is Map ? rawBody : const <Object?, Object?>{};
    final List<String> problems = <String>[];

    final String mount = _mountOf(body, problems);
    final DVModuleDeployment deployment = _deploymentOf(body, problems, id);
    final bool inSitemap = '${body['sitemap'] ?? 'include'}' != 'exclude';
    final _DVModuleModes modes = _modesOf(body, deployment, problems, id);
    final List<String> inheritedGlobals = _globalNamesOf(body, 'inherit');
    final List<String> requires = <String>[
      for (final Object? need in body['requires'] is List
          ? body['requires']! as List<Object?>
          : const <Object?>[])
        '$need',
    ];

    if (deployment == DVModuleDeployment.federated) {
      // A federated module is deployed by somebody else. The source beside
      // the parent is not what will answer, so nothing is read from it: the
      // verified manifest is the only description of the deployed module,
      // and if it cannot be verified there is nothing to mount.
      mounts.add(_federated(
        root: root,
        id: id,
        body: body,
        mount: mount,
        inSitemap: inSitemap,
        modes: modes,
        requires: requires,
        inheritedGlobals: inheritedGlobals,
        problems: problems,
      ));
      return;
    }

    final bool fromPackage = body['package'] is String &&
        (body['package']! as String).isNotEmpty;
    final String? sourcePath = _sourceOf(root, body, problems, id);

    if (sourcePath == null) {
      mounts.add(DVModuleMount(
        id: id,
        packageName: id,
        mount: mount,
        sourcePath: '',
        deployment: deployment,
        mounted: false,
        routes: const <DVModuleRoute>[],
        inSitemap: inSitemap,
        backend: modes.backend,
      requires: requires,
        inheritedGlobals: inheritedGlobals,
        shell: modes.shell,
        auth: modes.auth,
        theme: modes.theme,
        data: modes.data,
        problems: problems,
      ));
      return;
    }

    final String moduleRoot = p.normalize(p.join(root, sourcePath));
    if (!Directory(moduleRoot).existsSync()) {
      problems.add('dartvel.modules.$id.source.path is "$sourcePath", and there is no project there.');
      mounts.add(DVModuleMount(
        id: id,
        packageName: id,
        mount: mount,
        sourcePath: sourcePath,
        deployment: deployment,
        mounted: false,
        routes: const <DVModuleRoute>[],
        inSitemap: inSitemap,
        backend: modes.backend,
      requires: requires,
        inheritedGlobals: inheritedGlobals,
        shell: modes.shell,
        auth: modes.auth,
        theme: modes.theme,
        data: modes.data,
        problems: problems,
      ));
      return;
    }

    final Map<Object?, Object?> modulePubspec = _pubspec(moduleRoot);
    final Object? dartvel = modulePubspec['dartvel'];
    final Map<Object?, Object?> moduleSection = dartvel is Map ? dartvel : const <Object?, Object?>{};
    final Object? declared = moduleSection['module'];
    final Map<Object?, Object?> moduleDeclaration = declared is Map ? declared : const <Object?, Object?>{};
    final String packageName =
        modulePubspec['name'] is String ? modulePubspec['name']! as String : id;
    final String pagesDir =
        moduleSection['pagesDir'] is String ? moduleSection['pagesDir']! as String : 'lib/pages';
    final Object? flutterSection = modulePubspec['flutter'];
    final Object? declaredAssets =
        flutterSection is Map ? flutterSection['assets'] : null;
    final Map<String, String> assets = <String, String>{
      if (declaredAssets is List)
        for (final Object? asset in declaredAssets)
          if (asset is String && asset.isNotEmpty) asset: 'packages/$packageName/$asset',
    };

    final bool sharesPages =
        _exportFlag(moduleDeclaration, 'pages', problems);

    final Object? routesSection = moduleDeclaration['routes'];
    final String routeBase = routesSection is Map && routesSection['base'] is String
        ? _normalise(routesSection['base']! as String)
        : '/';

    // A backend-only module has no pages to mount, whatever is on disk:
    // the declaration says what the parent takes from it.
    final List<DVModuleRoute> routes = deployment == DVModuleDeployment.backendOnly || problems.isNotEmpty
        ? const <DVModuleRoute>[]
        : _routesOf(
            moduleRoot: moduleRoot,
            pagesDir: pagesDir,
            packageName: packageName,
            routeBase: routeBase,
            mount: mount,
            problems: problems,
          );

    mounts.add(DVModuleMount(
      id: id,
      packageName: packageName,
      mount: mount,
      sourcePath: sourcePath,
      deployment: deployment,
      // What the parent takes, and what the module has. A module that wrote
      // exports.pages: false keeps its pages: they stay on declaredRoutes so
      // `dartvel modules` can still show them, and every consumer that builds
      // an application reads `routes` and gets nothing, without having to
      // know this block exists.
      routes: sharesPages ? routes : const <DVModuleRoute>[],
      declaredRoutes: routes,
      assets: assets,
      name: moduleDeclaration['name'] is String ? moduleDeclaration['name']! as String : null,
      version: moduleDeclaration['version'] == null ? null : '${moduleDeclaration['version']}',
      routeBase: routeBase,
      inSitemap: inSitemap,
      backend: modes.backend,
      requires: requires,
      exportedGlobals: _globalNamesOf(moduleDeclaration, 'export'),
      exportsPages: sharesPages,
      exportsFunctions:
          _exportFlag(moduleDeclaration, 'functions', problems),
      exportedModels: _exportedModels(moduleDeclaration, problems),
      inheritedGlobals: inheritedGlobals,
      shell: modes.shell,
      auth: modes.auth,
      theme: modes.theme,
      data: modes.data,
      problems: problems,
      fromPackage: fromPackage,
      kind: moduleDeclaration['kind'] is String
          ? moduleDeclaration['kind']! as String
          : null,
      surface: moduleDeclaration['surface'] is String
          ? moduleDeclaration['surface']! as String
          : null,
      http: moduleSection['http'] is Map
          ? moduleSection['http']! as Map<Object?, Object?>
          : null,
      csp: _cspOf(moduleDeclaration, problems, id),
      start: _startOf(moduleDeclaration, problems, id),
      config: _configOf(body, problems, id),
      dependsOn: _dependsOnOf(moduleDeclaration, problems, id),
      isRequired: moduleDeclaration['required'] == true,
      description: moduleDeclaration['description'] is String
          ? moduleDeclaration['description']! as String
          : null,
      hooks: _hooksOf(moduleDeclaration, problems, id),
      settings: _settingsOf(moduleDeclaration, problems, id),
      enabledByDefault: body['enabled'] != false,
      ownedTables: _ownedTablesOf(moduleRoot),
      ui: _uiOf(moduleDeclaration, problems, id),
    ));
  });
  mounts.sort((DVModuleMount a, DVModuleMount b) => a.id.compareTo(b.id));
  return mounts;
}

/// `dartvel.module.csp`: directive names to the origins the module needs.
///
/// A module's pubspec is somebody else's text that ends up in a security
/// header, so anything that is not a plain origin under a fetch directive is
/// refused by name and nothing from that declaration is used.
Map<String, List<String>> _cspOf(
  Map<Object?, Object?> declaration,
  List<String> problems,
  String id,
) {
  final Object? csp = declaration['csp'];
  if (csp == null) return const <String, List<String>>{};
  if (csp is! Map) {
    problems.add('Module $id: dartvel.module.csp must map a directive, such '
        'as script-src, to a list of origins.');
    return const <String, List<String>>{};
  }
  final Map<String, List<String>> out = <String, List<String>>{};
  for (final MapEntry<Object?, Object?> entry in csp.entries) {
    final String directive = '${entry.key}'.trim().toLowerCase();
    final Object? sources = entry.value;
    if (!RegExp(r'^[a-z-]+-src$').hasMatch(directive) || sources is! List) {
      problems.add('Module $id: dartvel.module.csp.${entry.key} must be a '
          'fetch directive, such as script-src, with a list of origins.');
      return const <String, List<String>>{};
    }
    for (final Object? source in sources) {
      if (source is! String || !dvIsContentSecurityPolicyOrigin(source)) {
        problems.add('Module $id: dartvel.module.csp.$directive lists '
            '"$source", which is not an origin such as '
            'https://cdn.example.com. A module may add origins to the page '
            'policy and nothing else.');
        return const <String, List<String>>{};
      }
      (out[directive] ??= <String>[]).add(source);
    }
  }
  return out;
}

/// `dartvel.module.start`: the name of a top-level function, or null.
String? _startOf(
  Map<Object?, Object?> declaration,
  List<String> problems,
  String id,
) {
  final Object? start = declaration['start'];
  if (start == null) return null;
  if (start is! String || !RegExp(r'^[A-Za-z][A-Za-z0-9_]*$').hasMatch(start)) {
    problems.add('Module $id: dartvel.module.start is "$start", which is not '
        'the name of a top-level function in the module\'s main library.');
    return null;
  }
  return start;
}

/// `dartvel.module.ui`: the name of a top-level function in the module's
/// `ui.dart`, or null.
String? _uiOf(
  Map<Object?, Object?> declaration,
  List<String> problems,
  String id,
) {
  final Object? ui = declaration['ui'];
  if (ui == null) return null;
  if (ui is! String || !RegExp(r'^[A-Za-z][A-Za-z0-9_]*$').hasMatch(ui)) {
    problems.add('Module $id: dartvel.module.ui is "$ui", which is not the '
        "name of a top-level function in the module's lib/ui.dart.");
    return null;
  }
  return ui;
}

/// One table a module's data model owns.
class DVModuleOwnedTable {
  const DVModuleOwnedTable({
    required this.model,
    required this.table,
    required this.column,
  });

  /// The data model's name, which is what an uninstall says it deletes.
  final String model;

  /// The table as the module names it; the runtime adds a schema-isolated
  /// module's prefix.
  final String table;

  /// A column the table has, for the filter that picks every record.
  final String column;
}

/// The modules each mount depends on that the application does not mount,
/// one problem each. The build stops on them: a module switched on without
/// what it needs fails at the first call, in front of somebody.
List<String> dvModuleDependencyProblems(List<DVModuleMount> mounts) {
  final Set<String> mounted = <String>{for (final DVModuleMount m in mounts) m.id};
  return <String>[
    for (final DVModuleMount m in mounts)
      for (final String needed in m.dependsOn)
        if (!mounted.contains(needed))
          'Module ${m.id} depends on module "$needed", which this application '
              'does not mount. Mount it under dartvel.modules, or remove it '
              "from ${m.id}'s dartvel.module.dependsOn.",
  ];
}

const List<String> _hookEvents = <String>[
  'install',
  'enable',
  'disable',
  'uninstall',
  'upgrade',
];

/// `dartvel.module.dependsOn`: module ids.
List<String> _dependsOnOf(
  Map<Object?, Object?> declaration,
  List<String> problems,
  String id,
) {
  final Object? declared = declaration['dependsOn'];
  if (declared == null) return const <String>[];
  if (declared is! List) {
    problems.add('Module $id: dartvel.module.dependsOn must be a list of '
        'module ids, not "$declared".');
    return const <String>[];
  }
  return <String>[
    for (final Object? need in declared)
      if ('$need'.trim().isNotEmpty) '$need'.trim(),
  ];
}

/// `dartvel.module.hooks`: event to function name.
Map<String, String> _hooksOf(
  Map<Object?, Object?> declaration,
  List<String> problems,
  String id,
) {
  final Object? declared = declaration['hooks'];
  if (declared == null) return const <String, String>{};
  if (declared is! Map) {
    problems.add('Module $id: dartvel.module.hooks must map an event '
        '(${_hookEvents.join(', ')}) to a function name.');
    return const <String, String>{};
  }
  final Map<String, String> hooks = <String, String>{};
  for (final MapEntry<Object?, Object?> e in declared.entries) {
    final String event = '${e.key}';
    if (!_hookEvents.contains(event)) {
      problems.add('Module $id: dartvel.module.hooks.$event is not an event. '
          'The events are ${_hookEvents.join(', ')}.');
      continue;
    }
    final Object? name = e.value;
    if (name is! String || !RegExp(r'^[A-Za-z][A-Za-z0-9_]*$').hasMatch(name)) {
      problems.add('Module $id: dartvel.module.hooks.$event is "$name", which '
          'is not the name of a top-level function in the module\'s main '
          'library.');
      continue;
    }
    hooks[event] = name;
  }
  return hooks;
}

/// `dartvel.module.settings`: key to declaration, kept as declared.
Map<String, Object?> _settingsOf(
  Map<Object?, Object?> declaration,
  List<String> problems,
  String id,
) {
  final Object? declared = declaration['settings'];
  if (declared == null) return const <String, Object?>{};
  if (declared is! Map) {
    problems.add('Module $id: dartvel.module.settings must map a setting name '
        'to its declaration ({type, default, label}).');
    return const <String, Object?>{};
  }
  Object? plain(Object? value) => switch (value) {
        final Map<Object?, Object?> map => <String, Object?>{
            for (final MapEntry<Object?, Object?> e in map.entries)
              '${e.key}': plain(e.value),
          },
        final List<Object?> list => <Object?>[
            for (final Object? item in list) plain(item),
          ],
        _ => value,
      };
  final Map<String, Object?> settings = <String, Object?>{};
  for (final MapEntry<Object?, Object?> e in declared.entries) {
    final String key = '${e.key}';
    if (!RegExp(r'^[A-Za-z][A-Za-z0-9_]*$').hasMatch(key)) {
      problems.add('Module $id: setting "$key" needs a name made of letters, '
          'digits and underscores.');
      continue;
    }
    settings[key] = plain(e.value);
  }
  return settings;
}

/// The tables the module's data models own, from the schema its own
/// generator wrote. Empty when it has none or was not generated yet.
List<DVModuleOwnedTable> _ownedTablesOf(String moduleRoot) {
  final File schema =
      File(p.join(moduleRoot, '.dart_tool', 'dartvel_schema.g.json'));
  if (!schema.existsSync()) return const <DVModuleOwnedTable>[];
  final Object? decoded;
  try {
    decoded = jsonDecode(schema.readAsStringSync());
  } on FormatException {
    return const <DVModuleOwnedTable>[];
  }
  final Object? tables = decoded is Map ? decoded['moduleTables'] : null;
  if (tables is! List) return const <DVModuleOwnedTable>[];
  return <DVModuleOwnedTable>[
    for (final Object? table in tables)
      if (table is Map && table['table'] is String)
        DVModuleOwnedTable(
          model: '${table['model'] ?? table['table']}',
          table: table['table']! as String,
          column: table['columns'] is List &&
                  (table['columns']! as List).isNotEmpty
              ? '${(table['columns']! as List).first}'
              : 'id',
        ),
  ];
}

/// `dartvel.modules.<id>.config`: what the application tells the module.
Map<String, Object?> _configOf(
  Map<Object?, Object?> body,
  List<String> problems,
  String id,
) {
  final Object? config = body['config'];
  if (config == null) return const <String, Object?>{};
  if (config is! Map) {
    problems.add('dartvel.modules.$id.config must be a map of settings, not '
        '"$config".');
    return const <String, Object?>{};
  }
  Object? plain(Object? value) => switch (value) {
        final Map<Object?, Object?> map => <String, Object?>{
            for (final MapEntry<Object?, Object?> e in map.entries)
              '${e.key}': plain(e.value),
          },
        final List<Object?> list => <Object?>[
            for (final Object? item in list) plain(item),
          ],
        _ => value,
      };
  return plain(config)! as Map<String, Object?>;
}

/// One boolean under `exports` in [declaration], defaulting to true.
///
/// A value that is neither true nor false is refused by name rather than
/// falling back to the default. `pages: yes-please` reading as `pages: true`
/// is how a module silently shares what it wrote down that it keeps, and the
/// permissive default is the wrong way to fail.
bool _exportFlag(
  Map<Object?, Object?> declaration,
  String key,
  List<String> problems,
) {
  final Object? exports = declaration['exports'];
  if (exports is! Map) return true;
  final Object? value = exports[key];
  if (value == null) return true;
  if (value is bool) return value;
  problems.add(
    'dartvel.module.exports.$key is "$value". It is either true or false: '
    'true shares the module\'s $key with the parent, false keeps them to '
    'the module. A value that is neither cannot be honoured, and defaulting '
    'it to true would share what this line was written to keep.',
  );
  return true;
}

/// The model names under `exports.models`.
List<String> _exportedModels(
  Map<Object?, Object?> declaration,
  List<String> problems,
) {
  final Object? exports = declaration['exports'];
  if (exports is! Map) return const <String>[];
  final Object? models = exports['models'];
  if (models == null) return const <String>[];
  if (models is! List) {
    problems.add(
      'dartvel.module.exports.models is "$models". It is a list of model '
      'type names, as in [Product, Cart, Order], even when there is one.',
    );
    return const <String>[];
  }
  return <String>[
    for (final Object? model in models)
      if ('$model'.trim().isNotEmpty) '$model'.trim(),
  ];
}

/// The names under `globals.export` or `globals.inherit` in [declaration].
///
/// Names rather than types, which is how the specification writes them and
/// how anyone would: `export: [cart]` for a `Cart`.
List<String> _globalNamesOf(Map<Object?, Object?> declaration, String key) {
  final Object? globals = declaration['globals'];
  if (globals is! Map) return const <String>[];
  final Object? names = globals[key];
  if (names is! List) return const <String>[];
  return <String>[
    for (final Object? name in names)
      if ('$name'.trim().isNotEmpty) '$name'.trim(),
  ];
}

/// A federated mount: what the manifest says, once the manifest is trusted.
DVModuleMount _federated({
  required String root,
  required String id,
  required Map<Object?, Object?> body,
  required String mount,
  required bool inSitemap,
  required _DVModuleModes modes,
  required List<String> requires,
  required List<String> inheritedGlobals,
  required List<String> problems,
}) {
  DVModuleMount refused() => DVModuleMount(
        id: id,
        packageName: id,
        mount: mount,
        sourcePath: '${body['source'] is Map ? (body['source']! as Map)['path'] ?? '' : ''}',
        deployment: DVModuleDeployment.federated,
        mounted: false,
        routes: const <DVModuleRoute>[],
        inSitemap: inSitemap,
        backend: modes.backend,
      requires: requires,
        inheritedGlobals: inheritedGlobals,
        shell: modes.shell,
        auth: modes.auth,
        theme: modes.theme,
        data: modes.data,
        problems: problems,
      );

  final Object? manifestPath = body['manifest'];
  if (manifestPath is! String || manifestPath.isEmpty) {
    problems.add('dartvel.modules.$id is federated and declares no manifest. '
        'There is nothing to verify, so there is nothing to mount -- reading '
        'the source instead would quietly make it an embedded module.');
    return refused();
  }

  final File file = File(p.normalize(p.join(root, manifestPath)));
  if (!file.existsSync()) {
    problems.add('dartvel.modules.$id names the manifest "$manifestPath", '
        'and there is no file there.');
    return refused();
  }

  final Object? trustSection = body['trust'];
  final Map<String, String> trusted = <String, String>{
    if (trustSection is Map)
      for (final MapEntry<Object?, Object?> e in trustSection.entries)
        '${e.key}': '${e.value}',
  };
  if (trusted.isEmpty) {
    problems.add('dartvel.modules.$id is federated and trusts no signing '
        'key, so no manifest can be accepted. Declare trust.<keyId>.');
    return refused();
  }

  final DVModuleTrust trust = dvVerifyModuleManifest(
    file.readAsStringSync(),
    trustedKeys: trusted,
    expectedId: id,
    mountPath: mount,
  );
  if (!trust.accepted) {
    problems.add('dartvel.modules.$id: ${trust.reason}');
    return refused();
  }

  final DVModuleManifest manifest = trust.manifest!;
  final String? location = manifest.location;
  if (location == null || location.isEmpty) {
    // Verified, trusted, and no address to send anybody to: the routes would
    // be in the parent's sitemap and lead nowhere.
    problems.add('dartvel.modules.$id verified, and its manifest names no '
        'location, so there is nowhere for its routes to answer from.');
    return refused();
  }

  return DVModuleMount(
    id: id,
    packageName: id,
    mount: mount,
    sourcePath: '${body['source'] is Map ? (body['source']! as Map)['path'] ?? '' : ''}',
    deployment: DVModuleDeployment.federated,
    routes: <DVModuleRoute>[
      for (final String route in manifest.routes)
        DVModuleRoute(
          standalone: route,
          mounted: _join(mount, route),
          // Nothing to import: this module is not compiled in.
          import: '',
          file: '',
          widget: '',
        ),
    ],
    assets: manifest.assets,
    version: manifest.version,
    // What the module says it needs, from the manifest the parent verified:
    // the same statement as a source module's `requires`, about a module the
    // parent did not build.
    requires: <String>[...requires, ...manifest.capabilities]..sort(),
    inSitemap: inSitemap,
    location: location,
    problems: problems,
  );
}

/// The module's pages, as the parent will serve them.
List<DVModuleRoute> _routesOf({
  required String moduleRoot,
  required String pagesDir,
  required String packageName,
  required String routeBase,
  required String mount,
  required List<String> problems,
}) {
  final Directory pages = Directory(p.join(moduleRoot, pagesDir));
  if (!pages.existsSync()) return const <DVModuleRoute>[];

  final List<DVModuleRoute> routes = <DVModuleRoute>[];
  final List<File> files = pages
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) => f.path.endsWith('.dart'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));

  for (final File file in files) {
    final String basename = p.basename(file.path);
    // The same companions page discovery skips everywhere else.
    if (basename == '_layout.dart' || basename == '_guard.dart') continue;
    if (basename.endsWith('.loading.dart') || basename.endsWith('.error.dart')) continue;

    final String rel = p.relative(file.path, from: moduleRoot).replaceAll('\\', '/');
    final String? symbol = dvPageSymbol(file.readAsStringSync());
    if (symbol == null) {
      // A file under the pages directory that declares no page. The module
      // generates nothing for it, so there is nothing for the parent to
      // serve; said rather than mounted as a route that cannot build.
      problems.add('$rel declares no page, so it is not mounted.');
      continue;
    }
    final String standalone;
    try {
      standalone = _join(routeBase, RouteUtils.routeFor(rel, pagesDir));
    } on FormatException {
      // A page the module itself could not route is the module's problem;
      // mounting does not make it the parent's.
      continue;
    }
    // The module's own base comes off before the mount goes on.
    final String withoutBase = _stripBase(standalone, routeBase);
    routes.add(DVModuleRoute(
      standalone: standalone,
      mounted: _join(mount, withoutBase),
      import: 'package:$packageName/${rel.replaceFirst(RegExp(r'^lib/'), '')}',
      file: rel,
      widget: dvGeneratedPageWidgetName(symbol),
      pattern: RouteUtils.routeFor(rel, pagesDir),
    ));
  }
  routes.sort((DVModuleRoute a, DVModuleRoute b) => a.mounted.compareTo(b.mounted));
  return routes;
}

String _mountOf(Map<Object?, Object?> body, List<String> problems) {
  final Object? raw = body['mount'];
  final String mount = raw == null ? '/' : '$raw';
  if (!mount.startsWith('/')) {
    problems.add('A module\'s mount is a path: "$mount" does not begin with "/".');
    return '/';
  }
  return _normalise(mount);
}

String? _sourceOf(
  String root,
  Map<Object?, Object?> body,
  List<String> problems,
  String id,
) {
  // A dependency, as the specification's grant example mounts one: resolved
  // where pub resolved it, and returned relative to the parent like a source
  // path so everything downstream reads it the same way.
  final Object? package = body['package'];
  if (package is String && package.isNotEmpty) {
    final String? resolved = dvResolvePackageRoot(root, package);
    if (resolved == null) {
      problems.add('dartvel.modules.$id.package is "$package", and it does not '
          'resolve from .dart_tool/package_config.json. Add it as a '
          'dependency and run pub get.');
      return null;
    }
    return p.relative(resolved, from: root);
  }
  final Object? source = body['source'];
  final Object? path = source is Map ? source['path'] : source;
  if (path is String && path.isNotEmpty) return path;
  problems.add('dartvel.modules.$id needs a source.path pointing at the module\'s project.');
  return null;
}

DVModuleDeployment _deploymentOf(Map<Object?, Object?> body, List<String> problems, String id) {
  const Map<String, DVModuleDeployment> names = <String, DVModuleDeployment>{
    'embedded': DVModuleDeployment.embedded,
    'split-backend': DVModuleDeployment.splitBackend,
    'federated': DVModuleDeployment.federated,
    'backend-only': DVModuleDeployment.backendOnly,
  };
  final Object? raw = body['deployment'];
  if (raw == null) return DVModuleDeployment.embedded;
  final DVModuleDeployment? found = names['$raw'];
  if (found != null) return found;
  problems.add('dartvel.modules.$id.deployment is "$raw"; it is one of ${names.keys.join(', ')}.');
  return DVModuleDeployment.embedded;
}

/// A path with one leading slash and no trailing one; the root stays `/`.
String _normalise(String path) {
  final String trimmed = path.trim();
  final String withSlash = trimmed.startsWith('/') ? trimmed : '/$trimmed';
  final String withoutTrailing = withSlash.replaceAll(RegExp(r'/+$'), '');
  return withoutTrailing.isEmpty ? '/' : withoutTrailing;
}

/// [base] and [path] joined, without doubling the separator.
String _join(String base, String path) {
  final String left = _normalise(base);
  final String right = path == '/' ? '' : _normalise(path);
  if (left == '/') return right.isEmpty ? '/' : right;
  return right.isEmpty ? left : '$left$right';
}

/// [path] with [base] taken off the front.
String _stripBase(String path, String base) {
  final String left = _normalise(base);
  if (left == '/') return path;
  if (path == left) return '/';
  return path.startsWith('$left/') ? path.substring(left.length) : path;
}

Map<Object?, Object?> _pubspec(String root) {
  final File file = File(p.join(root, 'pubspec.yaml'));
  if (!file.existsSync()) return const <Object?, Object?>{};
  try {
    final Object? doc = loadYaml(file.readAsStringSync());
    return doc is Map ? doc : const <Object?, Object?>{};
  } on Object {
    return const <Object?, Object?>{};
  }
}

Map<Object?, Object?> _dartvelSection(String root) {
  final Object? section = _pubspec(root)['dartvel'];
  return section is Map ? section : const <Object?, Object?>{};
}

/// The four per-module modes, as declared.
class _DVModuleModes {
  const _DVModuleModes(this.shell, this.auth, this.theme, this.data, this.backend);

  final String shell;
  final String auth;
  final String theme;
  final String data;

  /// Where a separately deployed backend answers.
  final String? backend;
}

/// Reads `shell`, `auth`, `theme` and `data`, and refuses the combinations
/// that the deployment cannot honour.
///
/// The refusals are the point. A federated module runs in its own deployment,
/// so there is no shared process to inherit a session from and no shared
/// database to share -- which is precisely why the specification gives
/// federated auth a mode of its own. A declaration that says otherwise is not
/// a preference a build can honour; it is a module that quietly has no
/// session, and that reads as a login bug for as long as anybody is willing
/// to look for one.
_DVModuleModes _modesOf(
  Map<Object?, Object?> body,
  DVModuleDeployment deployment,
  List<String> problems,
  String id,
) {
  String mode(String key, String fallback, List<String> allowed) {
    final Object? raw = body[key];
    if (raw == null) return fallback;
    final String value = '$raw';
    if (allowed.contains(value)) return value;
    problems.add('dartvel.modules.$id.$key is "$value"; it is one of '
        '${allowed.join(', ')}.');
    return fallback;
  }

  // The defaults are the ones the deployment can actually honour. A module
  // compiled into the parent inherits its session and shares its database
  // because both are right there; a federated module is in another
  // deployment, where neither exists to inherit or share, so its defaults are
  // the federated ones. Defaulting everything to `inherit` and then refusing
  // it would make every federated module report two problems nobody wrote.
  final bool federated = deployment == DVModuleDeployment.federated;
  final String shell =
      mode('shell', 'inherit', const <String>['inherit', 'extend', 'override', 'none']);
  final String auth = mode('auth', federated ? 'federated' : 'inherit',
      const <String>['inherit', 'independent', 'federated', 'public']);
  final String theme = mode('theme', federated ? 'isolated' : 'inherit',
      const <String>['inherit', 'extend', 'override', 'isolated']);
  final String data = mode('data', federated ? 'remote' : 'shared',
      const <String>['shared', 'schema-isolated', 'database-isolated', 'remote']);

  if (federated) {
    // Explicitly, not by default: what is refused here is somebody having
    // written it down.
    if (body['auth'] != null && auth == 'inherit') {
      problems.add('dartvel.modules.$id is federated and declares '
          'auth: inherit. A federated module runs in its own deployment, so '
          'there is no parent session to inherit -- it would run with none. '
          'Use federated, independent or public.');
    }
    if (body['data'] != null && data == 'shared') {
      problems.add('dartvel.modules.$id is federated and declares '
          'data: shared. A federated module has no access to the parent\'s '
          'database. Use remote, or one of the isolated modes.');
    }
  }

  if (deployment == DVModuleDeployment.backendOnly) {
    for (final String key in const <String>['shell', 'theme']) {
      if (body[key] != null) {
        problems.add('dartvel.modules.$id is backend-only and declares '
            '$key. It contributes no pages, so there is nothing for a $key '
            'mode to apply to.');
      }
    }
  }

  final Object? backend = body['backend'];
  final String? backendUrl =
      backend == null || '$backend'.trim().isEmpty ? null : '$backend'.trim();
  if (deployment == DVModuleDeployment.splitBackend && backendUrl == null) {
    // The pages compile into the parent exactly as an embedded module's do,
    // so nothing looks wrong. Every call the module makes goes to the
    // parent's API, which does not serve those functions, and the answer is
    // a 404 from an application that was built, deployed and looks right.
    problems.add('dartvel.modules.$id is split-backend and declares no '
        'backend address, so its functions would be called on the parent\'s '
        'API, which does not serve them.');
  }

  return _DVModuleModes(shell, auth, theme, data, backendUrl);
}

/// Whether the parent at [root] generates [mount]'s client before its own.
///
/// A module mounted from source (`source.path`) always is. One mounted as a
/// package is when pub resolved it to a path outside the pub cache -- a
/// checkout of the developer's own, where the generated client is gitignored
/// and the parent cannot build without it -- and not when it is a published
/// package in the cache, which ships its client and is not this build's to
/// write into. [pubCache] is the cache's root, `PUB_CACHE` or `~/.pub-cache`
/// by default.
bool dvParentGeneratesModule(String root, DVModuleMount mount, {String? pubCache}) {
  if (mount.sourcePath.isEmpty) return false;
  final String project = dvModuleProjectRoot(root, mount);
  if (!Directory(project).existsSync()) return false;
  if (!mount.fromPackage) return true;
  final String? home = io.Platform.environment['HOME'] ?? io.Platform.environment['USERPROFILE'];
  final String? cache = pubCache ??
      io.Platform.environment['PUB_CACHE'] ??
      (home == null ? null : p.join(home, io.Platform.isWindows ? 'AppData/Local/Pub/Cache' : '.pub-cache'));
  if (cache == null) return false;
  return !p.isWithin(p.normalize(p.absolute(cache)), project);
}

/// Where [mount]'s project is, for the parent at [root]: its source path
/// under the parent when relative, itself when absolute.
String dvModuleProjectRoot(String root, DVModuleMount mount) =>
    p.normalize(p.absolute(p.join(root, mount.sourcePath)));
