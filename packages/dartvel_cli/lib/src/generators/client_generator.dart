import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dartvel_core/dartvel.dart'
    show
        DVAccessibilityDefaultControlsConfig,
        DVI18nLocales,
        DVCrashBuildMode,
        DVCrashConfig,
        DVFileStorageConfig,
        DVHostEntry,
        DVHosts,
        DVHostsParse,
        DVHomeWidgetSpec,
        DVLogConfig,
        DVPushConfig,
        DVSeoCard,
        dvHomeWidgetAnnotationArgs,
        dvHomeWidgetDeclaration,
        dvHomeWidgetDeclaredName,
        dvHomeWidgetId,
        dvHomeWidgetIsClass,
        dvHomeWidgetRoute,
        dvSourceDeclaresHomeWidget,
        DVPublicEnvLibrary,
        dvGeneratePublicEnvLibrary;

import '../build/runtime_packages.dart';
import 'assets_generator.dart';
import '../build/document_slots.dart' show dvWriteWebFileRefs;
import '../analysis/dart_source_lexer.dart';
import 'account_generator.dart';
import 'config_routes.dart';
import 'annotation_args.dart';
import 'function_body.dart';
import '../modules/described_api.dart' show dvClassName;
import '../graph/module_mounts.dart';
import 'route_blocks.dart';
import 'page_names.dart';
import 'model_names.dart';
import 'primary_constructors.dart';
import 'middleware_config.dart';
import 'page_policy.dart';
import 'push_runtime.dart';
import 'symbol_qualifier.dart';
import '../commands/build_command.dart' show dvTerminalOptInFrom;
import 'static_paths_generator.dart';
import 'package:dartvel_core/config.dart' show DVCopyrightConfig;
import 'package:file/local.dart';
import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../build/scene3d_native.dart' show dvScene3dEnabledIn;

import '../build/admin_mount.dart' show dvStudioDefine, dvStudioRouteMount;
import '../build/docs_mount.dart' show DVDocsMount, dvDocsMount;
import '../build/app_entry.dart' show dvAppEntryPath, dvAppEntrySource;
import '../build/native_splash.dart'
    show DVSplash, dvSplashLogicalWidth, dvWebSplashDarkImage, dvWebSplashImage;
import '../build/pwa_icons.dart'
    show DVPngError, DVRgbaImage, dvPngDecode, dvPngEncode, dvResizeRgba;
import '../build/page_text.dart';
import '../build/render_backends.dart';

import '../utils/helpers.dart';
import '../utils/logger.dart';
import 'route_utils.dart';
import '../commands/version_command.dart' show dartvelCliVersion;

/// Every `_layout.dart` under [pagesDir].
///
/// Extracted so discovery is testable on its own. It had no test until a
/// glob pattern was briefly turned into a literal string by an escaping slip
/// and nothing matched — the whole suite still passed, because a generator
/// that finds nothing does not fail. It emits a smaller file and the
/// application quietly loses its layouts.
List<File> discoverLayouts({required String root, required String pagesDir}) =>
    _discover(root: root, pagesDir: pagesDir, basename: '_layout.dart');

/// Every `_guard.dart` under [pagesDir]. See [discoverLayouts].
List<File> discoverGuards({required String root, required String pagesDir}) =>
    _discover(root: root, pagesDir: pagesDir, basename: '_guard.dart');

List<File> _discover({
  required String root,
  required String pagesDir,
  required String basename,
}) {
  final found = <File>[];

  // `**/` requires at least one directory, so the file directly in pagesDir
  // is not matched by it and has to be looked up by name. Layout discovery
  // already did this; guard discovery did not, so a root `_guard.dart` —
  // authorisation for the whole application — was silently ignored.
  final rootFile = File(p.join(root, pagesDir, basename));
  if (rootFile.existsSync()) found.add(rootFile);

  // Always '/': a glob separator is not a host path separator, and a
  // backslash is glob's escape character.
  for (final entity in Glob('$pagesDir/**/$basename').listFileSystemSync(
    const LocalFileSystem(),
    root: root,
    followLinks: false,
  )) {
    final file = File(entity.path);
    if (file.existsSync()) found.add(file);
  }

  // Deduplicated by absolute path, not trusted to be distinct.
  //
  // The root file is added by name above because `**/` is supposed to require
  // at least one directory. That held here and did not hold on CI, where the
  // same `_guard.dart` came back twice -- and a duplicated guard runs twice
  // while a duplicated layout wraps the page twice. Whichever way the glob
  // behaves, a file discovered once is the invariant.
  final Map<String, File> unique = <String, File>{
    for (final File file in found) p.canonicalize(file.absolute.path): file,
  };
  final List<File> result = unique.values.toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));
  return result;
}

class ClientGenerator {
  static Future<void> generate({
    required String root,
    required String pagesDir,
    required String pkgName,
    /// Accepted and not written anywhere. A build id in generated files
    /// rewrote every file on every build.
    String? buildId,
    /// Models whose pages Dartvel generates, so the router can serve them.
    List<StaticPathsProvider> publicPageModels = const <StaticPathsProvider>[],
    /// Modules this application mounts, with their pages already rebased
    /// under the mount point.
    List<DVModuleMount> modules = const <DVModuleMount>[],
    required String backendHost,
    required int backendPort,
    required String devBackendHost,
    required String prodBackendHost,
    required String apiBasePath,
    required List<String> envFiles,
    required String seoSiteName,
    required String seoTitle,
    required String seoDesc,
    required String seoImage,
    required String seoTwitter,
    required String defaultTransition,
    required int durationMs,
    required String curve,
    required bool normalizeTrailing,
    required String notFoundRedirect,
    required List<String> plugins,
    required bool ota,

    /// The rendering backends this build links, or null to derive them from
    /// `dartvel.terminal` as generation always has.
    ///
    /// The two are different questions, which is why the build now answers
    /// this one: the pubspec key adds the terminal to a GUI build, and the
    /// `-cli`/`-tui` suffix removes the GUI entirely. Deriving it here meant
    /// `dartvel build linux-cli` generated a main declaring a GUI backend the
    /// binary does not contain.
    Set<DVRenderBackend>? renderBackends,
    required YamlMap dv,

    /// What the routes file declares, when the caller has already read and
    /// checked it. Read here otherwise.
    DVConfigRoutes? configRoutes,
  }) async {
    _topLevelSymbolsBySource.clear();
    // The application's data model names, hidden from every framework
    // import and export below that sits beside the models: a model called
    // Post or Route is the only Post or Route the generated client and the
    // application see. See model_names.dart.
    final List<String> modelNames = dvDeclaredModelNames(root);
    final String hideModels = dvHideModelNames(modelNames);
    final DVConfigRoutes config =
        configRoutes ?? DVConfigRoutes.read(root: root, dv: dv);
    if (config.errors.isNotEmpty) {
      throw StateError(config.errors.join('\n'));
    }
    // dartvel.crashes, checked before anything is written, with the parser
    // the runtime uses at startup. Refused at startup is too late: the
    // application is on a device, and its crash reporting goes down with the
    // configuration on the one launch nobody is watching.
    // dartvel.fileStorage, with the parser the build used for the manifest
    // and Info.plist, so the runtime asks for exactly what was declared.
    final DVFileStorageConfig fileStorageConfig =
        DVFileStorageConfig.parse(_plain(dv['fileStorage']));
    if (fileStorageConfig.problems.isNotEmpty) {
      throw StateError('pubspec.yaml ${fileStorageConfig.problems.join('\n')}');
    }
    final DVCrashConfig crashConfig;
    try {
      crashConfig = DVCrashConfig.parse(_plain(dv['crashes']));
    } on ArgumentError catch (error) {
      throw StateError(
        'pubspec.yaml ${error.name}: ${error.message} (got ${error.invalidValue})',
      );
    }
    // dartvel.logging, refused here naming the key rather than at startup on
    // a device, where a refusal would leave the application without logs.
    final DVLogConfig logConfig;
    try {
      logConfig = DVLogConfig.parse(_plain(dv['logging']));
    } on ArgumentError catch (error) {
      throw StateError(
        'pubspec.yaml ${error.name}: ${error.message} (got ${error.invalidValue})',
      );
    }
    // dartvel.hosts, refused here naming every problem: a table the router
    // installs at start-up cannot be half right.
    final Object? seoSection = _plain(dv['seo']);
    final DVHostsParse hostsConfig = DVHosts.parse(
      _plain(dv['hosts']),
      defaultSiteUrl: seoSection is Map && seoSection['siteUrl'] is String
          ? seoSection['siteUrl']! as String
          : null,
    );
    if (hostsConfig.problems.isNotEmpty) {
      throw StateError('pubspec.yaml ${hostsConfig.problems.join('\n')}');
    }
    final List<String> crashesOff = <String>[
      for (final DVCrashBuildMode mode in DVCrashBuildMode.values)
        if (!crashConfig.enabledIn(mode)) mode.name,
    ];
    if (crashesOff.isNotEmpty) {
      log('dartvel: DV-CRASH-009 crash reporting is disabled for '
          '${crashesOff.join(', ')} builds, as dartvel.crashes declares.');
    }

    // Scan pages
    final pageGlob = Glob('$pagesDir/**.dart');
    final pageFiles = <File>[];
    final fs = const LocalFileSystem();
    for (final e in pageGlob.listFileSystemSync(
      fs,
      root: root,
      followLinks: false,
    )) {
      final path = e.path;
      final ioFile = File(path);
      if (!ioFile.existsSync()) continue;
      // Skip framework companion files from page discovery. A route page can be
      // either the legacy *.page.dart form or the spec form with @DVPage().
      final basename = p.basename(path);
      if (basename == '_layout.dart' || basename == '_guard.dart') continue;
      if (basename.endsWith('.loading.dart') ||
          basename.endsWith('.error.dart')) {
        continue;
      }
      pageFiles.add(ioFile);
    }
    pageFiles.sort((a, b) => a.path.compareTo(b.path));

    // Scan layouts: any _layout.dart under pagesDir
    // pagesDir is already a posix-style path; joining with the host
    // separator would break the pattern on Windows.
    final layoutGlob = Glob('$pagesDir/**/_layout.dart');
    final layoutFiles = <File>[];
    for (final e in layoutGlob.listFileSystemSync(
      fs,
      root: root,
      followLinks: false,
    )) {
      final ioFile = File(e.path);
      if (ioFile.existsSync()) layoutFiles.add(ioFile);
    }
    // Fallback: add root layout if present
    final rl = File(p.join(root, pagesDir, '_layout.dart'));
    if (rl.existsSync() && !layoutFiles.any((f) => p.equals(f.path, rl.path))) {
      layoutFiles.add(rl);
    }
    layoutFiles.sort((a, b) => a.path.compareTo(b.path));

    final pageImports = <String>[];
    // Each lowered page's body, keyed by its file under dartvel_client/pages.
    final pageBodyLibraries = <String, String>{};
    // Which page file an alias stands for, now that a lowered page's alias
    // names its body library rather than the file somebody wrote.
    final pageSourceByAlias = <String, String>{};
    final pageEntries = <_PageEntry>[];
    // dartvel.middleware: the groups a page may name. A page takes no global
    // list; that is for backend functions.
    final DVMiddlewareConfig middlewareConfig = dvReadMiddlewareConfig(root);
    final layoutImports = <String>[];
    final layoutMapByDir = <String, Map<String, String>>{}; // dir -> {i, class}

    for (var i = 0; i < pageFiles.length; i++) {
      final abs = pageFiles[i].path;
      final rel = p.relative(abs, from: root).replaceAll('\\', '/');
      final importPath = rel.replaceFirst(
        RegExp(r'^lib/'),
        'package:$pkgName/',
      );
      // Parse class name by scanning file for a page class or functional widget.
      final src = await File(abs).readAsString();
      // The annotation's own arguments blanked to spaces, for the patterns
      // that step over it to reach the declaration below. Offsets are
      // unchanged, so a match here still points into `src`.
      final maskedSrc = dvMaskAnnotationArgs(src, 'DVPage');
      final hasPageAnnotation = src.contains('@DVPage');
      final isLegacyPageFile = rel.endsWith('.page.dart');
      if (!hasPageAnnotation && !isLegacyPageFile) {
        continue;
      }
      // Only the class name is read from this match, so it can run on the
      // source with primary constructors spelled out: `class const
      // TeamPage({super.key}) extends DartvelPage` is a page too.
      final m =
          RegExp(
            r'(?:@DVPage\([^)]*\)\s*)?(?:@pragma\([^)]*\)\s*)*class\s+([A-Za-z_][A-Za-z0-9_]*)\s+extends\s+(DartvelPage|DVClassWidget)',
          ).firstMatch(
            // Strings and comments blanked: a page explaining "a class that
            // extends DVClassWidget" in prose is not a class page called
            // `that`, and reading it as one generated a router that called
            // `that()` and did not compile.
            dvDartSourceView(
              dvMaskAnnotationArgs(dvDesugarPrimaryConstructors(src), 'DVPage'),
            ).masked,
          );
      String className;
      String publicName;
      bool isFunctional = false;
      String? pageExpressionBody;
      String? serverState;
      DVFunctionBody? pageBody;
      Set<String> pageSourceSymbols = const <String>{};
      if (m != null) {
        className = m.group(1)!;
        if (className.startsWith('_')) {
          throw StateError(
            'Dartvel private class page input $className in $rel requires '
            'generated class body lowering before it can be emitted without '
            'per-source part files. Use a private expression-bodied @DVPage '
            'function for this generator pass.',
          );
        }
        publicName = className;
      } else {
        final mf = RegExp(
          r'@DVPage\([^)]*\)\s*(?:@pragma\([^)]*\)\s*)*(?:@DVFunctionalWidget\([^)]*\)\s*)?Widget\s+([A-Za-z_][A-Za-z0-9_]*)\(',
        ).firstMatch(maskedSrc);
        if (mf == null) {
          stderr.writeln(
            'dartvel: could not find class extending DartvelPage/DVClassWidget or @DVPage function in $rel',
          );
          continue;
        }
        className = mf.group(1)!;
        // `@DVFunctionalWidget(initServerState: getDashboard)` above the page:
        // the client function its loader calls. Read from the declaration
        // this match covers, so another function's annotation is not taken.
        serverState = RegExp(r'\binitServerState\s*:\s*([A-Za-z_][A-Za-z0-9_]*)')
            .firstMatch(src.substring(mf.start, mf.end))
            ?.group(1);
        if (className.startsWith('_')) {
          final openParen = mf.end - 1;
          final closeParen = _matchingParen(src, openParen);
          if (closeParen == -1) {
            throw StateError(
              'Dartvel private page input $className in $rel has an invalid '
              'parameter list.',
            );
          }
          final DVFunctionBody? body = dvFunctionBodyAfter(src, closeParen);
          if (body == null) {
            throw StateError(
              'Dartvel private page input $className in $rel has no body. A '
              'page is a function that returns a widget, either '
              'Widget $className(...) => DVBox(...) or with a block.',
            );
          }
          pageBody = body;
          pageExpressionBody = body.expression;
          pageSourceSymbols = _topLevelSourceSymbols(src);
          _refusePrivateReferences(
            body: body.isBlock ? body.statements! : body.expression!,
            source: src,
            rel: rel,
            pageName: className,
          );
        }
        publicName =
            className.startsWith('_') ? className.substring(1) : className;
        isFunctional = true;
      }

      pageSourceByAlias['p$i'] = importPath;

      // A lowered body is the page's own code, moved out of its file because
      // it may only use what the file exports. It used to be moved into the
      // router, and the router is eager: everything the body built was then
      // reachable from main(), so dart2js put every page in main.dart.js and
      // left the deferred import guarding a few constants. A built site
      // reported `deferredLibraryParts:{p0:[],p1:[],p2:[0],p3:[]}`.
      //
      // So the body gets a library of its own, reached only through the
      // router's deferred import. dart2js assigns code to a part by what
      // reaches it, and now the only way to this page's code is its
      // loadLibrary(). A package URI, not a relative one, because the SSG
      // builder writes these imports into a file under .dartvel/.
      if (pageBody != null) {
        final String file =
            '${_snakeCase(_generatedPageWidgetName(className).replaceFirst(RegExp(r'GeneratedPage$'), ''))}.g.dart';
        pageBodyLibraries[file] = _pageBodyLibrary(
          rel: rel,
          source: src,
          pkgName: pkgName,
          pageImport: importPath,
          alias: 'p$i',
          body: pageBody,
          sourceSymbols: pageSourceSymbols,
          hideModels: hideModels,
        );
        pageImports.add(
          "import 'package:$pkgName/dartvel_client/pages/$file' deferred as p$i;",
        );
      } else {
        pageImports.add("import '$importPath' deferred as p$i;");
      }

      String route;
      try {
        route = RouteUtils.routeFor(rel, pagesDir);
      } catch (e) {
        stderr.writeln('ERROR: Invalid route in $rel: ${e.toString()}');
        exit(1);
      }
      final dir = p.dirname(rel).replaceAll('\\', '/');

      // Detect optional .loading.dart and .error.dart siblings
      final String baseNoSuffix = rel
          .replaceFirst(RegExp(r'\.page\.dart$'), '')
          .replaceFirst(RegExp(r'\.dart$'), '');
      final loadingRel = '$baseNoSuffix.loading.dart';
      final errorRel = '$baseNoSuffix.error.dart';
      String? loadingAlias;
      String? errorAlias;
      // Function pages as well as class pages: `dartvel create` writes both
      // companions beside a function page, and they were never imported.
      //
      // A companion written as `@DVFunctionalWidget` declares no class: its
      // widget is generated into widgets.g.dart, which the router imports
      // already. Importing the companion file under a prefix and calling the
      // class through it named something that file does not declare, and the
      // generated client is excluded from analysis, so the build broke
      // rather than the check.
      if (File(p.join(root, loadingRel)).existsSync()) {
        if (_declaresCompanionClass(File(p.join(root, loadingRel)))) {
          final importPathL = loadingRel.replaceFirst(
            RegExp(r'^lib/'),
            'package:$pkgName/',
          );
          loadingAlias = 'pl$i';
          pageImports.add("import '$importPathL' as $loadingAlias;");
        } else {
          loadingAlias = '';
        }
      }
      if (File(p.join(root, errorRel)).existsSync()) {
        if (_declaresCompanionClass(File(p.join(root, errorRel)))) {
          final importPathE = errorRel.replaceFirst(
            RegExp(r'^lib/'),
            'package:$pkgName/',
          );
          errorAlias = 'pe$i';
          pageImports.add("import '$importPathE' as $errorAlias;");
        } else {
          errorAlias = '';
        }
      }

      pageEntries.add(
        _PageEntry(
          importIndex: '$i',
          className: className,
          publicName: publicName,
          generatedWidget: _generatedPageWidgetName(className),
          pageScaffold: _pageScaffoldSpec(src),
          policy: _pagePolicy(src),
          // An mfa: this cannot read stops the build rather than generating
          // the page open.
          mfa: dvMfaFromSource(src, annotation: 'DVPage', rel: rel, prefix: ''),
          // Read here because nothing else ever read it. The annotation's
          // only reader anywhere was the backend generator's spelling check,
          // which walks every file under lib/ and so validated the names on
          // a page against the sets written for an HTTP chain -- a green
          // build, a whitelisted key, and a route that ran nothing.
          middleware: _pageMiddleware(src, config: middlewareConfig),
          sitemap: _pageSitemap(src),
          description: _pageDescription(src),
          seoImage: _pageSeoImage(src),
          card: _pageCard(src, alias: 'p$i', symbols: _topLevelSourceSymbols(src)),
          route: route,
          directory: dir,
          isFunctional: isFunctional,
          expressionBody: pageExpressionBody,
          body: pageBody,
          sourceSymbols: pageSourceSymbols,
          // From the source this loop already holds. Guessing a filename from
          // the route name got /docs wrong and /cloud not at all, and would
          // have been lost on the next rebuild.
          text: dvPageText(src),
          loadingAlias: loadingAlias,
          errorAlias: errorAlias,
          serverState: serverState,
        ),
      );
    }

    final tabsLayouts = <_TabsLayout>[];
    // Import all layouts and build map by directory
    for (var j = 0; j < layoutFiles.length; j++) {
      final abs = layoutFiles[j].path;
      final rel = p.relative(abs, from: root).replaceAll('\\', '/');
      final importPath = rel.replaceFirst(
        RegExp(r'^lib/'),
        'package:$pkgName/',
      );
      // Primary constructors spelled out, so `class const Layout(...)
      // extends DartvelLayout` is found like `class Layout extends ...`.
      final src = dvDesugarPrimaryConstructors(await File(abs).readAsString());
      // A tabs layout is the shell its folder's pages render inside, not a
      // wrapper around each of them.
      final tabs = RegExp(
        r'class\s+([A-Za-z_][A-Za-z0-9_]*)\s+extends\s+DartvelTabsLayout\b',
      ).firstMatch(src);
      if (tabs != null) {
        final alias = 'l$j';
        layoutImports.add("import '$importPath' as $alias;");
        tabsLayouts.add(_TabsLayout(
          dir: p.dirname(rel).replaceAll('\\', '/'),
          rel: rel,
          alias: alias,
          className: tabs.group(1)!,
          tabs: _declaredTabs(src, rel),
        ));
        continue;
      }
      final m = RegExp(
        r'class\s+([A-Za-z_][A-Za-z0-9_]*)\s+extends\s+DartvelLayout',
      ).firstMatch(src);
      if (m == null) {
        stderr.writeln(
          'dartvel: could not find a class extending DartvelLayout in $rel',
        );
        continue;
      }
      final className = m.group(1)!;
      final alias = 'l$j';
      layoutImports.add("import '$importPath' as $alias;");
      final dir = p.dirname(rel).replaceAll('\\', '/');
      layoutMapByDir[dir] = {'i': '$j', 'class': className};
    }

    // Detect route conflicts (same computed route from multiple files)
    final routeToEntries = <String, List<_PageEntry>>{};
    for (final e in pageEntries) {
      routeToEntries.putIfAbsent(e.route, () => <_PageEntry>[]).add(e);
    }

    // dartvel.startRoutes: the page each installed target opens on. Refused
    // naming the problem, because a start page that is not a page is a blank
    // window on launch.
    final Map<String, String> startRoutes = _startRoutes(
        _plain(dv['startRoutes']), routeToEntries.keys.toSet());
    final conflicts = routeToEntries.entries.where((kv) => kv.value.length > 1);
    if (conflicts.isNotEmpty) {
      stderr.writeln('ERROR: Detected route conflicts:');
      for (final c in conflicts) {
        stderr.writeln('  Route "${c.key}" generated by:');
        for (final e in c.value) {
          // Best-effort: rebuild approximate file path from import alias index
          final alias = 'p${e.importIndex}';
          final String? source = pageSourceByAlias[alias];
          if (source != null) {
            stderr.writeln('    - $source');
            continue;
          }
          // Search from pageImports for matching alias
          try {
            final line = pageImports.firstWhere(
              (l) => l.contains(' as $alias;'),
            );
            final beforeAs = line.split(' as ').first;
            String path = beforeAs.trim();
            final impIdx = path.indexOf("import '");
            if (impIdx != -1) {
              var s = path.substring(impIdx + 8); // after "import '"
              final end = s.lastIndexOf("'");
              if (end != -1) s = s.substring(0, end);
              path = s;
            }
            stderr.writeln('    - ${path.trim()}');
          } catch (_) {
            stderr.writeln('    - alias $alias');
          }
        }
      }
      exit(41);
    }

    // Each page's DVRoutes member, decided once: the tabs below name pages by
    // it, and the typed targets are written from it.
    final pageTargetNames =
        _pageTargetNames(pageEntries.map((e) => e.route));
    final tabsShells = <_TabsShell>[
      for (final layout in tabsLayouts)
        _tabsShell(layout, pageEntries, pageTargetNames),
    ];
    final pagesInTabs = <_PageEntry>{
      for (final shell in tabsShells)
        for (final branch in shell.branches) ...branch.pages,
    };

    // Guards: scan for _guard.dart files and build a dir->alias map
    final guardImports = <String>[];
    final guardMapByDir = <String, String>{};
    // Through the discovery rather than a second copy of the glob. `**/`
    // requires at least one directory, so a `_guard.dart` sitting directly
    // in pagesDir -- authorisation over the whole application, the most
    // likely one anybody writes -- was never matched here. The helper was
    // fixed and tested; this was the other copy, and the generated router is
    // the half that matters.
    for (final File ioFile in discoverGuards(root: root, pagesDir: pagesDir)) {
      if (!ioFile.existsSync()) continue;
      final rel = p.relative(ioFile.path, from: root).replaceAll('\\', '/');
      final importPath = rel.replaceFirst(
        RegExp(r'^lib/'),
        'package:$pkgName/',
      );
      final alias = 'g${guardImports.length}';
      guardImports.add("import '$importPath' as $alias;");
      final dir = p.dirname(rel).replaceAll('\\', '/');
      guardMapByDir[dir] = alias;
    }

    // Ensure dirs
    // Ensure dirs
    Directory(p.join(root, '.dart_tool')).createSync();
    if (pageEntries.isEmpty) {
      log(
        'dartvel: no pages found under "$pagesDir" (looking for @DVPage() pages or legacy **/*.page.dart)',
      );
    }

    // Client runtime/helper – write only under lib/dartvel_client
    final libClientDir = Directory(p.join(root, 'lib', 'dartvel_client'))
      ..createSync(recursive: true);

    // The lowered page bodies, and nothing left over from a page that is gone:
    // a stale one still imports that page and stops the application
    // analysing over a file nobody wrote. Only files carrying the marker are
    // removed, so anything else put in that directory is left alone.
    final pageBodyDir = Directory(p.join(libClientDir.path, 'pages'));
    pageBodyLibraries.forEach((String file, String source) {
      File(p.join(pageBodyDir.path, file))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(source);
    });
    if (pageBodyDir.existsSync()) {
      for (final FileSystemEntity f in pageBodyDir.listSync()) {
        if (f is! File || pageBodyLibraries.containsKey(p.basename(f.path))) {
          continue;
        }
        if (f.readAsStringSync().startsWith(_pageBodyMarker)) f.deleteSync();
      }
      if (pageBodyDir.listSync().isEmpty) pageBodyDir.deleteSync();
    }
    // Public generated client barrel. Apps import this single file instead of
    // reaching into generated siblings.
    _generateApplicationEntry(root: root, pkgName: pkgName, title: seoSiteName, dv: dv);
    // The entry the build compiles: it keeps the process's arguments for
    // DV.run() and calls lib/main.dart's main. Only where there is one.
    final File appMain = File(p.join(root, 'lib', 'main.dart'));
    if (appMain.existsSync()) {
      File(p.join(root, dvAppEntryPath))
          .writeAsStringSync(dvAppEntrySource(pkgName, appMain.readAsStringSync()));
    }
    final clientFile = File(p.join(libClientDir.path, 'dartvel_client.dart'));
    // The generator's version is recorded here and nowhere else, so an
    // upgrade is one line of diff rather than a header change in every file.
    clientFile.writeAsStringSync('''
// GENERATED – do not edit.
// Generated by dartvel $dartvelCliVersion
${modelNames.isEmpty ? '' : '// ignore_for_file: $dvUndefinedHiddenName\n'}library dartvel_client;

// Core's own DV, for the server side, is in package:dartvel_core/dv.dart
// and not in this barrel: a page's DV is the application's.
//
// The cache's machinery stays out. dartvel.cache sets the store DV.Cache uses
// and the adapters switch store in code, through DV.Cache.withAdapter.
export 'package:dartvel_core/dartvel.dart'
    hide
        DVAtomicCacheAdapter,
        DVCacheAdapterRemove,
        DVCacheConfig,
        DVCacheConfigException,
        DVCacheStore,
        DVCacheTags,
        DVRedisSessionStore,
        DVSessionDriver,
        DVSessionsConfig,
        DVSessionsConfigException,
        DVCountingCacheAdapter,
        DVMemcachedConnect,
        DVMemcachedConnection,
        DVMemcachedException,
        DVRedisClient,
        DVRedisConnect,
        DVRedisConnection,
        DVRedisException,
        DVModelProbe,
        DVModelInput,
        DVModelRules,
        DVFieldRules${modelNames.map((String n) => ",\n        $n").join()};
export 'package:dartvel_flutter/dartvel_flutter.dart' hide DV${hideModels.isEmpty ? '' : ', ' + hideModels.substring(6)};
export 'application.g.dart' hide dartvelRunEmbedded;
export 'account.g.dart';
export 'assets.g.dart';
export 'web_files.g.dart';
export 'config.g.dart';
export 'dartvel_config.g.dart';
export 'dartvel_runtime.dart';
export 'env.g.dart';
export 'ai_tools.g.dart';
export 'ads.g.dart';
export 'analytics.g.dart';
export 'asyncapi.g.dart';
export 'functions.g.dart';
export 'flags.g.dart';
export 'http.g.dart';
export 'jobs.g.dart';
export 'client_jobs.g.dart';
export 'models.g.dart';
export 'device_models.g.dart';
export 'openapi.g.dart';
export 'platform_api.g.dart';
export 'policies.g.dart';
export 'privacy.g.dart';
export 'home_widgets.g.dart';
// The mounted modules and their pages as typed targets. Generated and never
// exported, so DV.Modules.<id>Routes was unreachable through the one import
// application code is told to use, and a link into a module had to be written
// out as a string -- which is the drift typed routes exist to prevent.
export 'modules.g.dart';
export 'router.g.dart';
export 'schedules.g.dart';
// The static-path manifest. It was generated and never exported, so the
// enumeration of a model's public pages was unreachable through the one
// import application code is told to use -- and unreachable to the build that
// has to know which pages to write.
export 'static_paths.g.dart';
export 'widgets.g.dart';
''');

    // Mirror config too for analyzer friendliness
    File(p.join(libClientDir.path, 'dartvel_config.g.dart')).writeAsStringSync(
      '''
// GENERATED – do not edit.
library dartvel_client_config;
const String dvBackendBindHost = '${esc(backendHost)}';
const int    dvBackendPort      = $backendPort;
const String dvDevBackendHost   = '${esc(devBackendHost)}';
const String dvProdBackendHost  = '${esc(prodBackendHost)}';
const String dvApiBasePath      = '${esc(apiBasePath)}';
''',
    );

    // What this binary links, which decides both the imports and the launch
    // code below. A build carrying both backends has a decision to make at
    // startup; one carrying only the terminal has none, and instead installs
    // the surface it is drawing on.
    // Through the same reader the build uses, not a second test of the same
    // key. `dv['terminal'] == true` answers false for `yes`, `"true"` and `1`
    // -- values a person writes meaning yes and YAML does not make booleans --
    // so a project that asked for a terminal got a main declaring a GUI
    // surface. dartvel build refuses those before generation and exits 78;
    // `dartvel routes` run by hand does not, and it is the same command the
    // build runs as a subprocess.
    final Set<DVRenderBackend> linked = renderBackends ??
        (dvTerminalOptInFrom(dv)
            ? const <DVRenderBackend>{
                DVRenderBackend.gui,
                DVRenderBackend.terminal,
              }
            : const <DVRenderBackend>{DVRenderBackend.gui});
    final bool dualMode = linked.contains(DVRenderBackend.gui) &&
        linked.contains(DVRenderBackend.terminal);
    final bool terminalOnly = linked.contains(DVRenderBackend.terminal) &&
        !linked.contains(DVRenderBackend.gui);

    // The runtimes a package supplies (hosts, spatial backends, the terminal
    // surface). Read from the project's resolved dependencies; none on a
    // free install, and nothing is linked for them then.
    final List<DVRuntimePackage> runtimePackages = dvRuntimePackages(root);
    final DVRuntimePackage? terminalProvider = runtimePackages
        .where((DVRuntimePackage package) =>
            package.terminalSurface != null && package.clientImport != null)
        .firstOrNull;
    if (terminalOnly && terminalProvider == null) {
      throw FormatException(dvRuntimeRefusal('terminal',
          because: 'A terminal-only build (-cli, -tui) uses the terminal runtime'));
    }

    // The release a crash report names: the pubspec's version, which is what
    // a store listing and an OTA patch are keyed by. A project without one
    // says so in every report rather than borrowing a number.
    final Object? pubspecVersion = (() {
      final File pubspec = File(p.join(root, 'pubspec.yaml'));
      if (!pubspec.existsSync()) return null;
      final Object? doc = loadYaml(pubspec.readAsStringSync());
      return doc is Map ? doc['version'] : null;
    })();
    final String crashRelease =
        pubspecVersion == null ? 'unversioned' : '$pubspecVersion';

    // dartvel.auth: false is an application with no accounts: there is no
    // session to ask for, and its server answers 404 at /auth/session.
    final bool restoresSession = AccountGenerator.readApi(dv).accounts;

    // Client runtime helper
    final runtimeDart = """
import 'dart:async' show unawaited;
import 'package:flutter/foundation.dart' show kReleaseMode, kIsWeb, defaultTargetPlatform, TargetPlatform, debugPrint;
import 'dart:io' show exit${dualMode ? ', stdin, stdout, stderr, File, Platform, Process, ProcessStartMode' : ''};
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:dartvel_core/dartvel.dart' show DVCredentialedOrigins, DVCrashConfig, DVLogConfig, DVFileStorageConfig, DVDevServerHost, dvDevBackendUrl, DVCrashSink, DVCrashStore, DVModuleRpc, DVStartupProfile, dvLiveWindowsPathFor, dvLocalAnalyticsDatabase;
import 'package:dartvel_core/framework.dart' show DVOfflineCalls, DVOfflineReplay, DVLocalModels, DVOfflineSync, dvLocalModelDatabase, dvLocalOfflineDatabase, dvOfflineSendOverHttp;
${_scene3dImportSource(dv)}${_configImportSource(dv)}import 'package:dartvel_flutter/dartvel_flutter.dart' show DV, DVAds, DVAuth, DVNetworkStatus, DVRememberedSession, DVSessionAuthProvider, DVSessionClient, dvSessionDeviceLabel, dvSessionTokenStoreFor,${dvPushRuntimeImports(_pushConfig(dv))} DVAppLifecycle, DVCrashInstallation, DVDeviceRuntime, DVDeviceStorage, DVPageStore, dvLoadInterfaceText, dvStartAppLifecycleBridge,${_hasMemoryConfig(dv) ? ' DVMemory, DVMemoryConfig,' : ''}${_hasDeviceKiosk(dv) ? ' DVPlatform,' : ''}${_hasDeviceProfileDisplays(dv) || _hasSharedStoreTuning(dv) || _hasWindowingDeclaration(dv) ? ' DVWindowManager,' : ''} DVWindowSharedStore, dvAppKeyStoreFor,${_hasWindowingDeclaration(dv) ? ' DVWindowingDeclaration,' : ''} DVLinuxBindings, DVWindowsBindings, DVMacosBindings, DVIosBindings, DVAndroidBindings, DVWebBindings, DVShorebirdUpdates, DVAppLaunch, DVHomeWidgets, DVNativeBridge, DVRouteTarget, DVWindowOptions, dvInstallApplicationLogging, DVRenderSurface${dualMode ? ', DVLaunchOutcome, resolveLaunchSurface, dvDisplayAvailable, dvTerminalFallbackPrompt, dvTerminalRunnerPathFor' : ''};
import 'dartvel_config.g.dart' as cfg;
${_runtimeImportSource(runtimePackages)}import 'home_widgets.g.dart' show dartvelHomeWidgets;
import 'flags.g.dart' show registerDartvelFlags;
import 'http.g.dart' show configureDartvelHttp;
import 'ads.g.dart' show dartvelAdsSettings;
import 'analytics.g.dart' show configureDartvelAnalytics, startDartvelInteractions;
import 'client_jobs.g.dart' show registerDartvelClientJobs;
import 'models.g.dart' show registerDartvelModels;
import 'device_models.g.dart' show registerDartvelDeviceModels;
import 'modules.g.dart' show registerDartvelModules, startDartvelModuleUi;
import 'client_schedules.g.dart' show dartvelStartClientSchedules;
import 'policies.g.dart' show dartvelRegisterPolicies;
import 'functions.g.dart' show DartvelClient, dvModuleRpcSend, dvModuleStateRefresh, dvQueuedCallSend;
import 'package:dartvel_core/dartvel.dart' show dvModuleRegistry;
import 'web_mcp.g.dart' show registerDartvelWebMcpTools;

/// Wires the generated runtime into the short `DV.baseUrl` / `DV.api(...)` API.
/// Called automatically during app/router initialization.
///
/// This runs while the router is being built, which is **before `runApp`**.
/// Nothing added here may assume a Flutter binding exists: reading
/// `WidgetsBinding.instance` throws at this point, the application never
/// reaches its first frame, and no package test catches it because a widget
/// test always has a binding already. What it looks like instead is the site
/// build reporting "Captured 0 of 4 routes" and blaming resource pressure.
/// Call `WidgetsFlutterBinding.ensureInitialized()` and use what it returns.
void configureDartvelRuntime({List<String> arguments = const <String>[]}) {
  // The application lifecycle, which had a setter called from nowhere but
  // its own test: an application observing DV.lifecycle.app saw
  // uninitialized for the life of the process. An enum that reports one
  // value forever is a field, not a signal.
  DV.lifecycle.setApp(DVAppLifecycle.booting);
  // And every state after this one, from the platform. booting and ready
  // were the only two anything ever set, so an application observing the
  // signal to save a draft when it goes into the background never saw
  // backgrounded and one refreshing on the way back never saw the return --
  // an enum whose other states existed and were produced by nothing.
  dvStartAppLifecycleBridge();
${_scene3dInstallSource(dv)}  DV.registerRuntime(
    baseUrl: () => DartvelRuntime.baseUrl,
    apiBasePath: () => DartvelRuntime.apiBasePath,
    api: DartvelRuntime.api,
  );
${_studioOn(dv) ? '  // Studio runs on this project\'s server: an installed app reads the pages\n  // it deployed from the backend at launch, and serves the ones meant for it.\n  DVPageStore.fromBackend = true;\n' : ''}  // A dispatched job is useless without its codec and handler, so they are
  // registered as part of configuring the runtime rather than left to the
  // application to remember.
  // Startup, phase by phase: what a device fleet is asked to answer for.
  DVStartupProfile.current.mark('configure');
  // Every codec and handler, the ones only a Flutter process can run too.
  registerDartvelClientJobs();
  // The flags this build declares, so a synced rule set naming one it does
  // not know is reported rather than silently ignored.
  registerDartvelFlags();
  registerDartvelModels();
  // Models kept on the visitor's device, read before the first frame so
  // context.global<Model>() has the kept value from the start.
  registerDartvelDeviceModels();
  // The modules this application mounts, so DV.Modules.<id> is the module
  // the build mounted rather than an unknown id.
  registerDartvelModules();
  // What each module adds to menus and the dashboard, in the client only.
  startDartvelModuleUi();
  // The hosts dartvel.http declares, before anything can call out: a
  // project that declared its gateway in pubspec.yaml otherwise met
  // DV-HTTP-001 on its first DV.Http request.
  configureDartvelHttp();
  // A module call carried to the backend goes the way every other call does.
  DVModuleRpc.transport = dvModuleRpcSend;
  // Which modules the server has switched on, mirrored so this client's
  // router and menus agree with it. Asked once now, without holding up the
  // first frame (the server already answers a switched-off module's pages
  // with not found), and again whenever DV.Modules.refresh() is called.
  dvModuleRegistry.refreshFromServer = dvModuleStateRefresh;
  unawaited(dvModuleRegistry.refresh());
  // What this application's @DVHomeWidget declarations are. The list was
  // generated, exported from the barrel and read by nothing -- so
  // DVHomeWidgets.publish took any string at all, and a misspelled id wrote
  // under a key no widget asks for and left the home screen showing its
  // placeholder, with true coming back to the caller.
  DVHomeWidgets.declare(dartvelHomeWidgets);
  DVStartupProfile.current.mark('generated');
  // The platform's native bindings -- clipboard, window, notifications and
  // the rest. Registered here rather than left to the application, because a
  // separate call the application had to remember is exactly how every real
  // app on Linux was throwing "binding not registered" from
  // DV.Platform.clipboard.copy().
  registerPlatformBindings();
  DVStartupProfile.current.mark('bindings');
${_runtimeInstallSource(runtimePackages, telegramConfigured: dv['telegram'] != null)}  // DV.Platform.fileStorage, after the bindings: on Android its directory is
  // the files directory they found. The declaration is dartvel.fileStorage.
  DVDeviceStorage.declare(
    appId: '$pkgName',
    config: DVFileStorageConfig.parse(${_dartLiteral(fileStorageConfig.toDeclaration(), 2)}),
  );
  // Crash reporting, after the bindings: on Android the directory the records
  // are kept in is the files directory they found. Before this nothing
  // installed the crash runtime, so a real application recorded no crash.
  installDartvelCrashReporting();
  // DV.log's destinations, after crash reporting so warnings become its
  // breadcrumbs: the platform log, the device's capped log file and, when
  // dartvel.logging.ship declares it, this application's own backend.
  dvInstallApplicationLogging(
    appId: '$pkgName',
    release: '${esc(crashRelease)}',
    config: DVLogConfig.parse(${_dartLiteral(logConfig.toDeclaration(), 2)}),
    api: DartvelRuntime.api,
  );
  // DV.Auth signs in through this application's own backend unless the
  // application configures another provider. A native session token is
  // sealed under the application key `dartvel key` manages before it is
  // written, and handed to every generated call; in a browser the server's
  // HttpOnly cookie is the session and no token is kept. After the bindings,
  // because on Android the token file goes in the directory they find. A
  // stored session is checked with the server at launch; the keyring is asked
  // nothing unless one is stored.
  //
  // In a browser the cookie goes to the page's own origin unless a fetch asks
  // for credentials, so a web build served from another origin than its API
  // was signed out on every call. The backend's origin is named, exactly, and
  // nothing else is: the server's half is dartvel.server.cors with
  // allowCredentials and the web build's origins listed.
  if (kIsWeb) {
    final String? credentials = DVCredentialedOrigins.allowBackend(DartvelRuntime.baseUrl);
    if (credentials != null) debugPrint('[dartvel] \$credentials');
  }
  final DVSessionClient dartvelSessions = DVSessionClient(
    api: DartvelRuntime.api,
    onToken: (String? token) => DartvelClient.setAuthToken(token ?? ''),
    tokens: kIsWeb ? null : dvSessionTokenStoreFor('$pkgName'),
    // The platform and the kind of client, so the sessions page tells
    // devices apart -- never a host name or anything else that names the
    // machine or the person.
    device: dvSessionDeviceLabel(),
    // The last session the server confirmed, kept on the device, so a launch
    // with no network starts signed in as it and is checked once it can be.
    remembered: const DVRememberedSession(),
  );
  DVSessionClient.install(dartvelSessions);
  DVAuth.installDefaultProvider(DVSessionAuthProvider(dartvelSessions));
  // Offline data models: every write is queued on this device, and this is
  // what sends the queue -- now, for whatever the last session left, and
  // again whenever DV.Platform.network says the server can be reached. It
  // posts as the signed-in person, with the headers every generated call
  // carries. The store is the platform's: a SQLite file on a device,
  // IndexedDB in a browser. Opened only when an offline model is used.
  DVOfflineSync.install(
    database: () => dvLocalOfflineDatabase('$pkgName', androidStateDirectory: DVDeviceRuntime.stateDirectory),
    send: dvOfflineSendOverHttp(
      endpoint: () => DartvelRuntime.api(DVOfflineReplay.path),
      headers: () => DartvelClient.defaultHeaders,
    ),
    reachability: DV.Platform.network.changes.map((DVNetworkStatus status) => status != DVNetworkStatus.offline),
    canReachTheServer: () => DV.Platform.network.canReachTheServer,
  );
  // Local data models (local: true) live on this device and nowhere else:
  // nothing is queued and nothing is sent. Their own file, apart from the
  // offline copies above, which sign-out clears and a protocol change
  // rebuilds. Opened only when a local model is used.
  DVLocalModels.install(
    database: () => dvLocalModelDatabase('$pkgName', androidStateDirectory: DVDeviceRuntime.stateDirectory),
  );
  // Backend functions declared offline: true: a call made while the server
  // cannot be reached is kept on this device -- in the local models' file,
  // which signing out does not clear -- and sent from here, oldest first,
  // now for whatever the last session left and again whenever
  // DV.Platform.network says the server can be reached.
  DVOfflineCalls.install(
    database: DVLocalModels.open,
    send: dvQueuedCallSend,
    reachability: DV.Platform.network.changes.map((DVNetworkStatus status) => status != DVNetworkStatus.offline),
    canReachTheServer: () => DV.Platform.network.canReachTheServer,
  );
  // A generated call refused for a missing second factor presents the
  // challenge over the current screen and is sent again once it is presented.
  DVAuth.installStepUp();
  // Who is signed in, asked once as the app starts -- in a browser too,
  // where the HttpOnly session cookie outlives a reload and nothing on the
  // page can read it. DV.Auth.currentUser and DV.Auth.user are the signed-in
  // person from then on; a 401 leaves the app signed out without an error.
${restoresSession ? '  unawaited(const DVAuth().restore().then<void>((_) {}, onError: (Object _) {}));\n' : '  // dartvel.auth: false -- no accounts, no session to restore.\n'}  // DV.Analytics from dartvel.analytics, over this device's own database:
  // consent belongs to the install. After the bindings, because the database
  // is opened as the runtime starts and on Android the directory it goes in
  // is the files directory they find; and after the flags, so the exposure
  // sink it connects is for flags the runtime knows. Nothing in a project
  // that declares no analytics.
  configureDartvelAnalytics(database: () => dvLocalAnalyticsDatabase('$pkgName', androidStateDirectory: DVDeviceRuntime.stateDirectory));
  // First-party interaction analytics from dartvel.analytics.interactions:
  // page views, clicks and named events, sent to this application's own
  // backend once the visitor consents. Nothing where the section is absent.
  startDartvelInteractions(api: DV.api);
  // DV.Ads from dartvel.ads: the IDs every DVAdSlot reads and the consent
  // category whose answer decides personalised or not. Null and inert in a
  // project that declares no ads.
  DVAds.configure(dartvelAdsSettings);
  // The arguments this process was started with -- a file association, a
  // dartvel:// link, a second launch -- and the launches that come after it.
  startDartvelLaunch(arguments);
  // World anchor tokens in the shared window store are encrypted under the
  // application key, and refused when there is none. The store has no
  // application id to name a key store by; this is the name `dartvel key`
  // manages. Set before any store below is made, and read only when a token
  // is first written, so no keyring is asked anything at startup.
  DVWindowSharedStore.defaultAppKeys = () => dvAppKeyStoreFor('$pkgName');
${dvPushRuntimeCall(_pushConfig(dv))}${_memoryConfigSource(dv)}${_windowingDeclarationSource(dv)}${_sharedStoreTuningSource(dv)}${_deviceKioskInstallSource(dv)}
  // Every @DVClientCron schedule, registered and ticking. The entries were
  // generated and nothing started them, so a schedule declared on a page
  // never ran once. Starts no timer when the application declares none.
  dartvelStartClientSchedules();

  // Every @DVPolicy class, registered before a page can ask whether to draw
  // an action: a client that registered nothing would hide every one of
  // them. The generated server registers the ones it can load -- every class
  // whose file does not reach Flutter -- before its first route exists.
  dartvelRegisterPolicies();

  // Reads stored Studio documents into memory so an override resolves during
  // navigation instead of flashing the compiled page first.
  unawaited(DVPageStore.prime());

  // Interface text changed in Studio's Translations screen: read from the
  // page the server rendered before the first frame, so the app takes over
  // with the words the page shows, and from the server for the language.
  unawaited(dvLoadInterfaceText());

  // The last phase is the one that matters to whoever is waiting: the frame
  // they can see. Measured after the frame rather than before it, because a
  // router that is built is not a screen that is up.
  //
  // The binding is ensured rather than assumed. This runs from the router's
  // constructor, before runApp, so on a real launch there is no binding yet
  // and `WidgetsBinding.instance` throws on a null check -- which took the
  // application down at startup rather than reporting a bad measurement. It
  // is idempotent and returns whatever binding is already installed, so a
  // test binding stays the one in use.
  WidgetsFlutterBinding.ensureInitialized().addPostFrameCallback((_) {
    DVStartupProfile.current.mark('first frame');
    // Ready here rather than at the end of configuration: a router that is
    // built is not a screen somebody can see, which is the same reason the
    // startup profile measures the frame instead of the constructor.
    DV.lifecycle.setApp(DVAppLifecycle.ready);
  });
}

/// Installs DV.Crashes for this application: FlutterError.onError,
/// PlatformDispatcher.onError and the isolate's (or the window's) error
/// listeners, each chained to whatever handler was already there, and the
/// reports the previous run left sent now.
///
/// Returns null under `flutter test`, where the test framework owns those
/// hooks, unless [evenUnderTest]. [store] and [sink] replace the defaults.
DVCrashInstallation? installDartvelCrashReporting({DVCrashStore? store, DVCrashSink? sink, bool evenUnderTest = false}) =>
    DV.Crashes.installApplication(
      appId: '$pkgName',
      release: '${esc(crashRelease)}',
      // dartvel.crashes, as the build checked it.
      config: DVCrashConfig.parse(${_dartLiteral(crashConfig.toDeclaration(), 3)}),
      // The backend a Dartvel sink sends to: the one this runtime calls.
      api: DartvelRuntime.api,
      store: store,
      sink: sink,
      evenUnderTest: evenUnderTest,
    );

${dvPushRuntimeFunction(_pushConfig(dv))}${_launchNegotiationSource(linked, terminalProvider)}

/// Takes the single-instance lock and opens what this launch asked for, or
/// hands it to the process that has the lock and ends this one. Desktop
/// only: elsewhere a launch has no arguments and no second process.
void startDartvelLaunch(List<String> arguments) {
${_deviceProfileInstallSource(dv)}  if (kIsWeb) return;
  final bool desktop = switch (defaultTargetPlatform) {
    TargetPlatform.linux || TargetPlatform.windows || TargetPlatform.macOS => true,
    _ => false,
  };
  if (!desktop) {
    // Android and iOS carry the link on the launch rather than on argv: the
    // Activity's intent on one, the two AppDelegate overrides dartvel build
    // writes on the other. Both ends of that were built and nothing joined
    // them up, because this function starts on desktop and returned here --
    // so a home widget's tap opened the application at its own starting
    // route. It comes up, at the wrong place, which is what makes it a bug
    // nobody reports.
    //
    // After the first frame, because DV.Navigation throws without a router
    // and this runs from the router's constructor, before runApp. invoke
    // rather than require, because a platform with no binding for the name
    // must still start.
    //
    // An app icon's quick action is the same link, and on iOS it can also
    // arrive while the application runs, so it is read again on resume.
    DVAppLaunch.followLaunchLinks(
      link: () => DVNativeBridge.invoke<String>('deepLinks.initial'),
      open: (String route) async =>
          DV.Navigation.navigate(DVRouteTarget(route)),
      platform: defaultTargetPlatform,
    );
    return;
  }
  unawaited(DVAppLaunch.start(
    appId: '$pkgName',
    arguments: arguments,
    open: (String route) async {
      await DV.Platform.window.open(DVRouteTarget(route), options: DVWindowOptions.external);
    },
  ).then((result) {
    // A second launch has done its job once its arguments are handed over;
    // staying open would be a second window of the same application.
    if (!result.isPrimary) exit(0);
    // The one that stays publishes what it has open beside its lock, for
    // `dartvel inspect windows` to read while it runs.
    DV.Platform.window.publishLiveWindows(dvLiveWindowsPathFor('$pkgName'), app: '$pkgName');
  }));
}

/// Loads the running platform's native libraries and wires its bindings.
///
/// One switch over the platform, not four ifs that could each be true on a
/// mis-detected host. A platform whose libraries are missing -- a headless
/// container without X11 -- is reported and carried on from, because an app
/// that cannot copy to the clipboard is still an app.
void registerPlatformBindings() {
  // The browser's bindings: clipboard, sharing, permissions and the rest, over
  // dart:js_interop. This was a bare return, so in every web application
  // DV.Platform.clipboard threw "not registered" and a Copy button copied
  // nothing. The native classes below are not reached: dart:ffi is not there.
  if (kIsWeb) {
    DVWebBindings.register();
    // The app's AI-tool backend functions, offered to the browser's agent
    // where the browser has WebMCP (document.modelContext). Each calls the
    // client function the app calls, so its policy decides.
    registerDartvelWebMcpTools();
    return;
  }
  // DV.Updates on a build made with Shorebird's engine, whose updater is
  // already in the process; on any other build this registers nothing.
  DVShorebirdUpdates.register();
  final bool registered = switch (defaultTargetPlatform) {
    TargetPlatform.linux => DVLinuxBindings.register(),
    TargetPlatform.windows => DVWindowsBindings.register(),
    TargetPlatform.macOS => DVMacosBindings.register(),
    TargetPlatform.iOS => DVIosBindings.register(),
    // Android was missing, and the default below reported success for it: so
    // every Android binding -- clipboard, haptics, sharing, and now the
    // kiosk -- was dead in every real application while the capability list
    // claimed them.
    TargetPlatform.android => DVAndroidBindings.register(),
    _ => true,
  };
  if (!registered) {
    final String? why = defaultTargetPlatform == TargetPlatform.android
        ? DVAndroidBindings.lastFailure
        : null;
    debugPrint('[dartvel] native bindings for \$defaultTargetPlatform did not '
        'load; platform APIs will report themselves unbound.'
        '\${why == null ? '' : ' \$why'}');
  }
}

class DartvelRuntime {
  static const String _override = String.fromEnvironment('DARTVEL_BACKEND_URL', defaultValue: '');
  static bool _emulatorNoteShown = false;

  static String _adjustDevHost(String url) {
    // A phone that opened the preview from `dartvel dev` on the LAN has no
    // backend on its own localhost; the machine that served the page does.
    if (kIsWeb) return kReleaseMode ? url : dvDevBackendUrl(url, page: Uri.base);
    try {
      final u = Uri.parse(url);
      final host = (u.host).toLowerCase();
      final isLocal = host == 'localhost' || host == '127.0.0.1';
      // A development build paired with `dartvel dev` reaches
      // the backend on the machine running it, not on the phone.
      final paired = DVDevServerHost.current;
      if (!kReleaseMode && isLocal && paired != null) {
        return u.replace(host: paired).toString();
      }
      final onAndroid = defaultTargetPlatform == TargetPlatform.android;
      if (onAndroid && isLocal) {
        final updated = u.replace(host: '10.0.2.2').toString();
        if (!_emulatorNoteShown) {
          _emulatorNoteShown = true;
          debugPrint('''\n=== DARTVEL DEV ===\nDetected Android emulator. Using 10.0.2.2 for backend.\nBase: \$url -> \$updated\n===================\n''');
        }
        return updated;
      }
    } catch (_) {}
    return url;
  }

  static String get baseUrl {
    if (_override.isNotEmpty) return _override;
${_moduleBackendSource(dv)}    // A web-server build is served by the binary that answers its API, on
    // the same origin. dartvel.prodBackendHost names another deployment's
    // backend, and posting there from the binary's own pages reached a host
    // that may not exist.
    if (kIsWeb && kReleaseMode && const bool.fromEnvironment('DARTVEL_WEB_SERVER')) {
      return Uri.base.origin;
    }
    final url = kReleaseMode ? cfg.dvProdBackendHost : cfg.dvDevBackendHost;
    return _adjustDevHost(url);
  }

  static String get apiBasePath => cfg.dvApiBasePath;

  static Uri api(String path) {
    final base = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    final api  = apiBasePath.startsWith('/') ? apiBasePath : '/\$apiBasePath';
    final sub  = path.startsWith('/') ? path : '/\$path';
    return Uri.parse('\$base\$api\$sub');
  }

  /// [path] from the backend's root, outside the API base path: where a
  /// backend function declaring `rawPath` is served.
  static Uri raw(String path) {
    final base = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    final sub  = path.startsWith('/') ? path : '/\$path';
    return Uri.parse('\$base\$sub');
  }
}
""";
    File(
      p.join(libClientDir.path, 'dartvel_runtime.dart'),
    ).writeAsStringSync(runtimeDart);

    // --- Env handling: load .env files and expose PUBLIC_* keys
    final envMap = <String, String>{};
    for (final f in envFiles) {
      final m = RouteUtils.parseEnvFile(f, root);
      if (m.isNotEmpty) {
        log('dartvel: loaded env file: $f');
        envMap.addAll(m); // later files override earlier
      }
    }
    // One emitter, shared with the build_runner router builder. The PUBLIC_
    // filter is the structural half of the secrets guarantee, and it used to
    // exist twice -- either copy editable without the other noticing.
    final DVPublicEnvLibrary envLibrary = dvGeneratePublicEnvLibrary(envMap);
    for (final skipped in envLibrary.skipped) {
      log('dartvel: "$skipped" is not a usable Dart name and was left out of '
          'env.g.dart. Rename it to letters, digits and underscores.');
    }
    File(
      p.join(libClientDir.path, 'env.g.dart'),
    ).writeAsStringSync(envLibrary.source);

    // Router
    //
    // Deduplicated by whole line. The fixed imports above and the ones read
    // out of the page files overlap -- a page that imports
    // package:dartvel_flutter, which most do, made the router import it
    // twice. That is a warning, and a Flutter package's CI runs `flutter
    // analyze`, which fails on warnings: a build going red in somebody's
    // project through no fault of theirs, in a file they are told not to
    // edit.
    //
    // A route per home widget. The specification says a home widget acts
    // like a page and that Dartvel generates one that centres its content --
    // so it is a real route, which is what lets the widget launch the
    // application at itself and a page navigate back to it. A widget in a
    // list and in no router is a launch that opens the not-found page.
    //
    // Scanned here rather than beside the routes, because a widget declared
    // as a class is the application's own and the route names it where it
    // lives: the import has to be in the set below, which is built first.
    final List<_HomeWidgetEntry> homeWidgetEntries =
        _homeWidgetEntriesIn(root, pkgName);
    final List<DVHomeWidgetSpec> homeWidgets = homeWidgetEntries
        .map((_HomeWidgetEntry e) => e.spec)
        .toList(growable: false);

    // By line rather than by URI, because two aliases for one library are
    // two different imports and both are wanted. A Set keeps insertion
    // order, so the header stays at the top.
    // A host on auto_route mounts this application's pages through
    // dartvelAutoRoutes, generated only when the project depends on it.
    // Prefixed: auto_route and go_router both export a RouteMatch.
    final bool autoRoute = _dependsOn(root, 'auto_route');
    final imports = <String>{
      "import 'dart:async';",
      "import 'package:flutter/foundation.dart' show SynchronousFuture;",
      if (autoRoute) "import 'package:auto_route/auto_route.dart' as auto_route;",
      // The models' names hidden, so Route.publicPage is the model's and not
      // ambiguous with Flutter's Route.
      "import 'package:material_ui/material_ui.dart'$hideModels;",
      "import 'package:go_router/go_router.dart'$hideModels;",
      "import 'package:dartvel_flutter/dartvel_flutter.dart'$hideModels;",
      "import 'config.g.dart';",
      // Flutter's navigator types, by prefix: Route and Page are ordinary
      // names for a data model, which the router sees too.
      "import 'package:flutter/widgets.dart' as dv_nav;",
      "import 'dartvel_config.g.dart';",
      "import 'dartvel_runtime.dart';",
      "import 'studio_documents.g.dart' show dartvelStudioDocuments;",
      "import 'modules_data.g.dart' show dartvelModuleRouteOwners;",
      "import 'package:dartvel_core/dartvel.dart' show dvModuleRegistry;",
      "import 'env.g.dart';",
      "import 'functions.g.dart';",
      // The client functions a page's initServerState names, prefixed so one
      // can never be shadowed by a page's own alias.
      if (pageEntries.any((_PageEntry e) => e.serverState != null))
        "import 'functions.g.dart' as dvServerState;",
      "import 'models.g.dart';",
      "import 'widgets.g.dart';",
      ...pageImports,
      ...layoutImports,
      ...guardImports,
      // The routes file, whose top-level `routes` the router mounts.
      if (config.exists) "import '${config.importUri(pkgName)}' as dv_config;",
      // Where a home widget declared as a class lives. Not deferred and not
      // aliased: the route names the type directly, and the file is the
      // application's own rather than a page whose loading this splits.
      for (final _HomeWidgetEntry e in homeWidgetEntries)
        if (e.importPath case final String path) "import '$path';",
      // One import per mounted module: its pages are its own generated
      // widgets, under an alias so two modules cannot collide.
      for (final DVModuleMount m in modules)
        // Federated modules are deployed elsewhere and are not compiled in;
        // importing one would build a second copy of an application that is
        // already running somewhere else.
        if (m.routes.isNotEmpty && m.compiledIntoParent)
          "import '${m.clientImport}' as ${_moduleAlias(m.id)};",
    }.join('\n');

    // Parse routingRedirects
    final redirects = <Map<String, String>>[];
    if (dv['routingRedirects'] is YamlList) {
      for (final r in (dv['routingRedirects'] as YamlList)) {
        if (r is YamlMap && r['from'] != null && r['to'] != null) {
          redirects.add({
            'from': r['from'].toString(),
            'to': r['to'].toString(),
          });
        }
      }
    }

    // i18n (query strategy), read as the SEO head and Studio read it. With
    // nothing declared the router passes the requested language through.
    final DVI18nLocales i18nRead = DVI18nLocales.parse(dv);
    final i18nParam = i18nRead.param;
    final i18nDefault = i18nRead.declared ? i18nRead.defaultLocale : '';
    final i18nLocales = i18nRead.declared ? i18nRead.locales : const <String>[];
    final i18nLocalesLit = i18nLocales.map((s) => "'${esc(s)}'").join(', ');

    String wrapWithLayouts(String dir, String innerExpr) {
      // Build ancestor chain from pagesDir to current dir (inclusive)
      final parts = <String>[];
      var cur = dir;
      while (true) {
        parts.add(cur);
        if (cur == pagesDir) break;
        final parent = p.dirname(cur).replaceAll(r'\', '/');
        if (parent == cur) break;
        cur = parent;
      }
      final chain = parts.reversed
          .where((d) => layoutMapByDir.containsKey(d))
          .map((d) => layoutMapByDir[d]!)
          .toList();
      var expr = innerExpr;
      // Deepest first, so each layout wraps the ones below it and the root
      // layout is outermost. Wrapping root first put a nested layout around
      // the root one: a docs sidebar drew around the site header.
      for (final m in chain.reversed) {
        final idx = m['i']!;
        final cls = m['class']!;
        expr = 'l$idx.$cls(child: $expr)';
      }
      return expr;
    }

    String guardRedirectFor(
      String dir,
      String? policy, [
      List<String> middleware = const <String>[],
      String? mfa,
    ]) {
      // Build ancestor chain from pagesDir to dir; collect guards
      final parts = <String>[];
      var cur = dir;
      while (true) {
        parts.add(cur);
        if (cur == pagesDir) break;
        final parent = p.dirname(cur).replaceAll(r'\', '/');
        if (parent == cur) break;
        cur = parent;
      }
      final chain = parts.reversed
          .where((d) => guardMapByDir.containsKey(d))
          .map((d) => guardMapByDir[d]!)
          .toList();
      // One redirect however many guards, and the directory chain first: a
      // page can be under a guarded folder and carry a policy of its own,
      // and replacing the chain with the policy would quietly drop the
      // folder's guard.
      return dvPageGuardChain(
        directoryGuards: chain,
        policy: policy,
        middleware: middleware,
        mfa: mfa,
      );
    }

    // A route per model that asked Dartvel to generate its pages. Without
    // these, generatePages produced a list of paths and nothing that
    // served them, so every generated page rendered the application's own
    // not-found screen.
    final modelRoutesSrc = publicPageModels
        .map(
          (m) => '''
    GoRoute(
      path: '${m.route}',
      pageBuilder: (context, state) => NoTransitionPage<void>(
        child: ${m.className}.publicPage(
          state.pathParameters['${m.param}'] ?? '',
        ),
      ),
    ),''',
        )
        .join('\n');

    // DVPageShell, because the specification says a home widget acts like a
    // DVPage and supports the same shell properties -- and a page's
    // properties are what DVPageShell applies. Without it the declared
    // title, safe area, platform shell and selection were parsed and then
    // dropped: the page rendered, under the status bar, with no title, which
    // reads as a styling problem rather than as a property nothing acts on.
    final homeWidgetRoutesSrc = homeWidgetEntries
        .map(
          (_HomeWidgetEntry e) => '''
    GoRoute(
      path: '${e.spec.route}',
      pageBuilder: (context, state) => NoTransitionPage<void>(
        child: DVPageShell(
          spec: ${e.scaffold},
          child: ${e.heading == null || e.heading!.isEmpty ? 'Center(child: ${e.spec.name}())' : "Center(child: Column(mainAxisSize: .min, children: <Widget>[DVText('${esc(e.heading!)}').modifier(const DVModifier().semanticHeading(1)), const SizedBox(height: 16), ${e.spec.name}()]))"},
        ),
      ),
    ),''',
        )
        .join('\n');


    // One page's view: everything its route draws -- lifecycle, route state,
    // i18n, data, SEO, layouts, shell -- around [body], which is where the
    // page goes. The route calls it with the page (or a Studio document that
    // overrides it); Studio's canvas calls it through dartvelPagePreview, so
    // a page on the canvas is drawn by the same code as the page on the site
    // rather than by a copy of it that can drift.
    String pageViewSrc(_PageEntry e) => '''
/// The page at `${esc(e.route)}` as its route draws it, with [body] where the
/// page goes and, unless [layout] is false, its layouts around it.
Widget _dvView${e.generatedWidget}(Map<String, String> params, Map<String, String> query, Widget body, {bool layout = true, Widget Function(Widget child)? outerLayout}) {
  final page = const ${e.generatedWidget}();
  // The page's own lifecycle, so context.lifecycle.page reaches a
  // signal that moves. Without this the getter threw: the enum, the
  // signal type and the refusal message all existed, and nothing ever
  // created one for a page.
  //
  // Inside the route rather than around the router, because two pages
  // are alive at once whenever one is leaving as the next enters, and
  // a single signal would report whichever moved last for both.
  // The consent banner is not placed here: DVPageShell draws it over the
  // page, outside the page's scroll view and its layouts. Placed here it
  // was inside both, sized to the content, and drawn at the end of a long
  // page where nobody saw it.
  final withLifecycle = DVPageLifecycleHost(child: body);
  final withState = DartvelRouteState(params: params, query: query, child: withLifecycle);

  // i18n scope using the configured query parameter strategy.
  final i18nParam = '${esc(i18nParam)}';
  final i18nDefault = '${esc(i18nDefault)}';
  final i18nLocales = <String>[$i18nLocalesLit];
  final langRaw = query[i18nParam];
  final langTag = (i18nLocales.isEmpty && i18nDefault.isEmpty)
      ? (langRaw ?? '')
      : (DvI18n.normalize(langRaw, i18nLocales, i18nDefault.isEmpty ? (langRaw ?? '') : i18nDefault));
  final withI18n = DvI18nScope(localeTag: langTag, child: withState);

  final loaderWrapped = DvDataLoader(
    load: () => page.loadData(params, query),
    // Run again when the route's params or query change -- not on every
    // rebuild, which hands the loader a new closure each time.
    dependsOn: '\$params|\$query',
    child: withI18n,
${(() {
      final la = e.loadingAlias;
      final ea = e.errorAlias;
      // A class page names its companions after the class. A function
      // page has no class, so they take the public name, capitalised:
      // _aboutPage is answered by AboutPageLoading and AboutPageError.
      final companion = e.isFunctional
          ? '${e.publicName[0].toUpperCase()}${e.publicName.substring(1)}'
          : e.className;
      final lc = '${companion}Loading';
      final ec = '${companion}Error';
      final b = StringBuffer();
      if (la != null && la.isNotEmpty) {
        b.writeln("    loading: $la.$lc(),");
      } else if (la != null) {
        // A functional companion: the class is the client's own.
        b.writeln("    loading: $lc(),");
      } else {
        b.writeln("    loading: const DvDefaultLoading(),");
      }
      if (ea != null && ea.isNotEmpty) {
        b.writeln("    error: $ea.$ec(),");
      } else if (ea != null) {
        b.writeln("    error: $ec(),");
      } else {
        b.writeln("    error: const DvDefaultError(),");
      }
      return b.toString();
    })()}  );

  final seoWrapped = DartvelSeo(
    // The title the page declared, underneath whatever its own
    // buildWebSeo returns. dvStaticPage already writes that title into
    // the prerendered index.html, so a crawler saw it and a person did
    // not: Flutter boots, DartvelSeo applies SeoProps.empty, and the
    // project default overwrites the route's own title in the tab.
    //
    // Taken from the scaffold spec rather than pasted in as a literal,
    // so one declaration feeds the app bar, the static file and this.
    props: SeoProps(title: page.pageScaffold.title)
        .merge(page.buildWebSeo(params, query)),
    defaults: _defaultSeo,
    // The page's own scroll view inside its layouts: a layout that fills the
    // screen (the page Expanded over a bottom bar) left a page that does not
    // scroll by itself cut off at the bar. Steps aside wherever the shell
    // scrolls the page. See DVPageBody.
    child: DVPageBody(child: loaderWrapped),
  );
  final ownLayouts = layout ? ${wrapWithLayouts(e.directory, 'seoWrapped')} : seoWrapped;
  // A parent mounting this project as a module puts its own layouts here,
  // inside the page shell and around the page's.
  final layoutWrapped = outerLayout == null ? ownLayouts : outerLayout(ownLayouts);
  return DVPageShell(
    spec: page.pageScaffold,
    child: layoutWrapped,
  );
}
''';

    // One page's route. [path] is relative when the page is nested under
    // another inside a tab; [pushed] pages take the platform's push, which is
    // what carries the iOS back swipe.
    String pageRouteSrc(
      _PageEntry e, {
      String? path,
      bool pushed = false,
      String children = '',
    }) =>
        '''
    GoRoute(
      path: '${esc(path ?? e.route)}',
${guardRedirectFor(e.directory, e.policy, e.middleware, e.mfa)}      pageBuilder: (context, state) {
        final params = Map<String, String>.from(state.pathParameters);
        final query  = Map<String, String>.from(state.uri.queryParameters);
        final page = const ${e.generatedWidget}();
        // A stored Studio document overrides this compiled page: the
        // compiled one is the entrypoint the app shipped with, and the
        // editor has to be able to change it.
        final pageShellWrapped = _dvView${e.generatedWidget}(params, query, DVStudioPageRoute('${esc(e.route)}', fallback: page));
${pushed && e.isFunctional ? '' : '''        final spec = ${e.isFunctional ? '_projectDefaultTransition' : '''page.transition == const PageTransitionSpec()
            ? _projectDefaultTransition
            : page.transition'''};
'''}${!pushed ? '' : e.isFunctional ? '        // Pushed inside a stack: the platform\'s push, with its back swipe.\n        return MaterialPage<void>(key: state.pageKey, child: pageShellWrapped);\n' : '        if (page.transition == const PageTransitionSpec()) {\n          return MaterialPage<void>(key: state.pageKey, child: pageShellWrapped);\n        }\n'}${pushed && e.isFunctional ? '' : '''        return dvTransitionPage(
          key: state.pageKey,
          child: pageShellWrapped,
          spec: spec,
        );
'''}      },${children.isEmpty ? '' : '\n      routes: <RouteBase>[\n$children\n      ],'}
    )
  ''';

    // A page in a tab, with the pages pushed over it inside its routes.
    String tabPageSrc(_TabsBranch branch, _PageEntry e) {
      final parent = branch.parentOf(e);
      final kids = <_PageEntry>[
        for (final other in branch.pages)
          if (identical(branch.parentOf(other), e)) other,
      ];
      return pageRouteSrc(
        e,
        path: parent == null
            ? e.route
            : e.route.substring(
                parent.route == '/' ? 1 : parent.route.length + 1),
        pushed: parent != null,
        children: kids.map((k) => tabPageSrc(branch, k)).join(',\n'),
      );
    }

    final routesSrc = <String>[
      for (final e in pageEntries)
        if (!pagesInTabs.contains(e)) pageRouteSrc(e),
      // A tabs folder: one StatefulShellRoute, a branch per tab, and its
      // layout building the frame around them.
      for (final shell in tabsShells)
        '''
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) =>
          ${shell.layout.alias}.${shell.layout.className}(shell: dvShellNavigation(shell)),
      branches: <StatefulShellBranch>[
${shell.branches.map((b) => '        StatefulShellBranch(routes: <RouteBase>[\n${tabPageSrc(b, b.root)}\n        ]),').join('\n')}
      ],
    )''',
    ].join(',\n');

    // What each route can fetch and show before you go there. DVNavLink
    // cannot know how to build a route; the router does, so it says.
    // Semantics from the start, not when Flutter guesses a screen reader is
    // present. On by default, because two things depend on it and both are
    // broken without it: the browser has no elements to focus, so the first
    // Tab is spent entering the canvas and every stop after is off by one;
    // and a screen reader only works once the tree exists, which Flutter
    // otherwise decides by detection rather than by being told.
    //
    // `dartvel: semantics: false` turns it off, for an app that has measured
    // the tree costing more than it is worth.
    final semanticsSetting = _dartvelSemantics(root);
    final semanticsEnabled = semanticsSetting is bool
        ? semanticsSetting
        : (semanticsSetting is YamlMap
            ? (semanticsSetting['enabled'] as bool? ?? true)
            : true);
    final semanticsCall = semanticsEnabled
        ? '  dvEnsureSemantics();'
        : '  // Semantics off: dartvel.semantics is false in pubspec.yaml.';

    // Teach the page middleware who this application considers signed in.
    //
    // DVPageMiddleware.isSignedIn defaults to null and null default-denies,
    // which is the right answer for a page that declared authentication in
    // an application with no way to check it -- and the wrong one for every
    // application that has auth, because the guard would then refuse the
    // people who just signed in. A feature nobody can use stays broken
    // quietly, so the router that carries the key also carries the answer.
    //
    // ??= so an application that wired its own resolver first keeps it, and
    // only when some page declared the key, so a router for an application
    // with no auth never touches DV.Auth.
    final bool anyPageAuthenticates =
        pageEntries.any((e) => e.middleware.contains('auth'));
    final String pageMiddlewareInstall = anyPageAuthenticates
        ? '  DVPageMiddleware.isSignedIn ??= () async => '
            'DV.Auth.currentUser != null;'
        : '';

    // dartvel.hosts: the table the client routes by on the web, installed
    // before the router is built. Nothing at all without hosts.
    final DVHosts hostsTable = hostsConfig.hosts;
    String hostField(String name, String? value) =>
        value == null ? '' : " $name: '${esc(value)}',";
    final String hostsTableSrc = hostsTable.isEmpty
        ? ''
        : '\n/// dartvel.hosts: which host shows which part of the route tree.\n'
            'const DVHosts dartvelHosts = DVHosts(<DVHostEntry>[\n'
            '${hostsTable.entries.map((DVHostEntry e) => "  DVHostEntry(${hostField('pattern', e.pattern)}${hostField('siteUrl', e.siteUrl)}${hostField('mount', e.mount)}${hostField('name', e.name)}${hostField('description', e.description)}),").join('\n')}\n'
            ']);\n';
    final String hostsInstall =
        hostsTable.isEmpty ? '' : '  dvUseHosts(dartvelHosts);';

    // The text each route's page contains, taken from the source this
    // generator already has in hand. The build used to guess the file from
    // the route name and get it wrong: /docs picked up a code sample and
    // /cloud found nothing, because a route name is not a filename and a
    // rebuild would lose whatever was patched in by hand.
    final routeText = <String, List<String>>{};
    for (final e in pageEntries) {
      if (e.text.isEmpty) continue;
      routeText.putIfAbsent(e.route, () => e.text);
    }
    // Written on every generation, and generation runs as part of every
    // build, so it cannot go stale behind a rebuild.
    File(p.join(root, '.dart_tool', 'dartvel_route_text.json'))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(routeText));

    final String deferredPageLoadersSrc = <String>{
      for (final e in pageEntries)
        '  ${_generatedPageWidgetName(e.publicName)}.loadLibrary,\n',
    }.join();
    final routeCapabilities = pageEntries
        .map((e) {
          final widgetName = _generatedPageWidgetName(e.publicName);
          final String preload = '''
  DVRoutePreloaders.register(
    '${esc(e.route)}',
    $widgetName.loadLibrary,
  );''';
          // A guarded page previews only what is public about it -- its
          // title and that it needs signing in. Building the page on a hover
          // would show a signed-out reader what the guard protects.
          if (guardRedirectFor(e.directory, e.policy, e.middleware, e.mfa).isNotEmpty) {
            final String? title = RegExp(
              r"""title: ('(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*")""",
            ).firstMatch(e.pageScaffold)?.group(1);
            return '''
$preload
  DVRoutePreviews.registerGuarded(
    '${esc(e.route)}',${title == null ? '' : '\n    title: $title,'}
  );''';
          }
          return '''
$preload
  DVRoutePreviews.register(
    '${esc(e.route)}',
    (BuildContext context) => const $widgetName(),
  );''';
        })
        .toSet()
        .join('\n');

    // A route per page of every mounted module, serving the module's own
    // generated page at the mounted path. Without these the routes would be
    // in the index and the sitemap while the application answered its own
    // not-found page for every one of them.
    // A module's auth mode, at run time at last. It was read and carried
    // into the registry and that was all: a module mounted `auth: public`
    // sat behind the parent's guard exactly as one mounted `auth: inherit`
    // did, so the mode was a comment with a typed accessor in front of it.
    //
    // Inherit is the parent's own guard on the module's routes -- the guard
    // over the pages directory, which is what protects the application
    // rather than one section of it. Public is no guard, which is the whole
    // point of the word: a documentation module mounted into an application
    // everybody has to sign into is a documentation module nobody can read.
    // Independent and federated have their own session elsewhere, so the
    // parent's guard is not theirs to apply either.
    final String inheritedGuard = guardRedirectFor(pagesDir, null);
    // The theme and the chrome a module's pages render in, where the parent
    // asked for either. Only here: wrapping the parent's own pages would be
    // the mode applying to the wrong half of the application. Inherit emits
    // nothing, because that is what not wrapping already does.
    //
    // The theme is outside the chrome, and the order matters: the module's
    // header is built with the module's theme only if the theme is the outer
    // of the two. The other way round gives a module a header painted in the
    // application's colours above a page painted in its own.
    String themed(DVModuleMount m, String child) => m.theme == 'inherit'
        ? child
        : "dvModuleTheme(context, '${esc(m.id)}', $child)";
    String shelled(DVModuleMount m, String child) => m.shell == 'inherit'
        ? child
        : "dvModuleShell(context, '${esc(m.id)}', $child)";
    // A mounted page as the module's own route draws it: its route state (so
    // context.dvParams and context.dvQuery work), data, SEO and page shell,
    // with the parent's layouts inside the shell when the module inherits
    // the shell. Built bare it had none of these.
    String mountedPage(DVModuleMount m, DVModuleRoute r) {
      final String alias = _moduleAlias(m.id);
      final String pattern = r.pattern.isEmpty ? r.standalone : r.pattern;
      final String outer = m.shell == 'inherit' ? ', outerLayout: (Widget child) => ${wrapWithLayouts(pagesDir, 'child')}' : '';
      return "$alias.dartvelModulePage('${esc(pattern)}', Map<String, String>.from(state.pathParameters), Map<String, String>.from(state.uri.queryParameters)$outer) ?? const $alias.${r.widget}()";
    }
    final moduleRoutesSrc = <String>[
      for (final DVModuleMount m in modules)
        if (m.compiledIntoParent)
          for (final DVModuleRoute r in m.routes)
          '''
    GoRoute(
      path: '${esc(r.mounted)}',
${m.auth == 'inherit' ? inheritedGuard : ''}      pageBuilder: (context, state) => NoTransitionPage<void>(
        child: ${themed(m, shelled(m, mountedPage(m, r)))},
      ),
    ),''',
    ].join('\n');
    // The four blocks of the route list, joined with a separator only where
    // one is missing. Each block used to prefix its own comma and each got
    // it right alone; two of them present at once put a comma after a block
    // that already ended in one, which the compiler reports as "Expected an
    // identifier, but got ','" against a file nobody wrote. It survived
    // because no project here had both a model page and a home widget, so
    // two blocks were never both present in a build.
    // Which page routes the router will not open without a guard passing.
    //
    // The generator is the only thing that knows -- it just built the
    // redirect chain -- and until now it threw the answer away, so the
    // sitemap writer scraped `path:` literals out of this file and published
    // every private route it found. Written down here so the answer travels
    // with the router instead of being guessed from it.
    //
    // Page routes only. Model public pages are public by annotation, and a
    // module mount carries its own `sitemap: include|exclude`.
    // dartvel.auth.pages: the prebuilt account pages, each at its configured
    // path. A page the application put at the same path is the application's
    // and gets no generated route; its entry still points there.
    final accountPages = AccountGenerator.readPages(dv);
    final servedAccountPages = <AccountPageRoute>[
      for (final page in accountPages)
        if (!pageEntries.any((e) => e.route == page.path) &&
            !config.routes.any((r) => r.path == page.path))
          page,
    ];
    final guardedRoutes = <String>{
      for (final e in pageEntries)
        if (guardRedirectFor(e.directory, e.policy, e.middleware, e.mfa).isNotEmpty)
          e.route,
      for (final page in servedAccountPages)
        if (page.requiresSession) page.path,
      // A config route behind a redirect, or behind the application guard,
      // which covers config routes as it covers pages.
      for (final r in config.routes)
        if (r.guarded || guardMapByDir.containsKey(pagesDir)) r.path,
    };
    final uncachedRoutesSrc = "<String>[${config.routes.where((r) => !r.cache).map((r) => "'${esc(r.path)}'").join(', ')}]";

    final guardedRoutesSrc = guardedRoutes.isEmpty
        ? '<String>[]'
        : "<String>[\n  ${guardedRoutes.map((r) => "'${esc(r)}',").join('\n  ')}\n]";

    // What each page's own `@DVPage(sitemap: ...)` said, for the build that
    // writes sitemap.xml. Here for the same reason the guarded list is: the
    // build cannot read a Dart annotation, and until now every route was
    // written out as a <loc> and nothing else because nothing carried the
    // answer across.
    //
    // Only the pages that said something. A route with no entry takes the
    // project defaults, and a priority nobody asked for says the same thing
    // as no priority at all in more bytes.
    final sitemapEntries = <String, String>{
      for (final e in pageEntries)
        if (e.sitemap != null) e.route: e.sitemap!,
    };
    final sitemapEntriesSrc = sitemapEntries.isEmpty
        ? '<String, DVPageSitemap>{}'
        : '<String, DVPageSitemap>{\n'
              // No const on the values: the map is declared const, so one
              // there is unnecessary_const in every generated router.
              '${sitemapEntries.entries.map((en) => "  '${esc(en.key)}': ${en.value},").join('\n')}'
              '\n}';

    // dartvel.platformApi.oauth: where the generated authorization endpoint
    // sends a person to answer a partner's request. Without it the endpoint
    // redirected to a path the router did not have, and every authorization
    // ended on the application's not-found page.
    final Object? platformApiDeclared = dv['platformApi'];
    final bool servesOAuthConsent = platformApiDeclared is Map &&
        platformApiDeclared['oauth'] != null &&
        platformApiDeclared['oauth'] != false;
    final oauthConsentRouteSrc = servesOAuthConsent
        ? '''
    GoRoute(
      path: '/oauth/consent',
      pageBuilder: (context, state) => NoTransitionPage<void>(
        child: DV.Auth.OAuthConsentPage(
          query: Map<String, String>.from(state.uri.queryParameters),
          apiBase: DartvelRuntime.api(''),
          headers: () => DartvelClient.defaultHeaders,
        ),
      ),
    ),'''
        : '';

    // @DVPage(mfa: ...): where an unsatisfied page sends a person, and where
    // the challenge brings them back from. Only when some page declares one,
    // and not over a page the application put at the same path.
    final bool servesSecondFactor = pageEntries.any((e) => e.mfa != null) &&
        !pageEntries.any((e) => e.route == '/second-factor');
    final secondFactorRouteSrc = servesSecondFactor
        ? '''
    GoRoute(
      path: '/second-factor',
      pageBuilder: (context, state) => NoTransitionPage<void>(
        child: DV.Auth.SecondFactorPage(from: state.uri.queryParameters['from']),
      ),
    ),'''
        : '';

    // The two pages an application shows when a page cannot be shown: a path
    // with nothing at it, and a path the device cannot reach. Both were
    // documents the build wrote by hand, outside the router, so neither had a
    // theme, a capture or an editor -- and the offline one could not have been
    // a page in principle, being served exactly when the network is gone.
    //
    // Not in the manifest or DVRoutes: that list is the pages this
    // application wrote, and an error page is neither. dvNotFoundRoute and
    // dvOfflineRoute are how anything names them.
    final Set<String> applicationRoutes = <String>{
      for (final _PageEntry e in pageEntries) e.route,
      for (final DVConfigRoute r in config.routes) r.path,
    };
    final Object? sitemapSeo = _plain(dv['seo']);
    // dartvel.seo.card: the global link-preview card, merged under each
    // page's own as every SEO field is. A key it does not know stops the
    // build rather than being read as unset.
    final DVSeoCard? globalCard;
    try {
      globalCard = DVSeoCard.fromConfig(sitemapSeo is Map ? sitemapSeo['card'] : null);
    } on ArgumentError catch (error) {
      throw StateError('${error.name} ${error.invalidValue}: ${error.message}');
    }
    final String globalCardSrc = globalCard == null ? '' : '\n  card: ${globalCard.dartSource},';
    final String? sitemapSiteUrl = sitemapSeo is Map && sitemapSeo['siteUrl'] is String && (sitemapSeo['siteUrl'] as String).trim().isNotEmpty
        ? (sitemapSeo['siteUrl'] as String).trim()
        : null;
    final String errorRoutesSrc = dvJoinRouteBlocks(<String>[
      if (!applicationRoutes.contains('/404'))
        '''
    GoRoute(
      path: '/404',
      pageBuilder: (context, state) => NoTransitionPage<void>(
        child: DVNotFoundPage(route: state.uri.toString()),
      ),
    ),''',
      if (!applicationRoutes.contains('/offline'))
        '''
    GoRoute(
      path: '/offline',
      pageBuilder: (context, state) => NoTransitionPage<void>(
        child: DVOfflinePage(from: state.uri.queryParameters['from']),
      ),
    ),''',
      // The readable /sitemap page, wherever there is a sitemap.xml for it
      // to read (dartvel.seo.siteUrl). Its site name and description are the
      // same defaults every other page's SEO starts from.
      if (sitemapSiteUrl != null && !applicationRoutes.contains('/sitemap'))
        '''
    GoRoute(
      path: '/sitemap',
      pageBuilder: (context, state) => NoTransitionPage<void>(
        child: DVSitemapPage(siteName: _defaultSeo.siteName, description: _defaultSeo.description, siteUrl: '${esc(sitemapSiteUrl)}'),
      ),
    ),''',
    ]);

    // Behind DVAccountPages.requireSession but sign-up. The endpoints each
    // page calls refuse without a session anyway; the gate is what makes that
    // a sign-in rather than a page of failed requests.
    final accountRoutesSrc = servedAccountPages
        .map((page) => '''
    GoRoute(
      path: '${esc(page.path)}',
${page.requiresSession ? '      redirect: (context, state) => DVAccountPages.requireSession(context, state),\n' : ''}      pageBuilder: (context, state) => NoTransitionPage<void>(
        child: Scaffold(body: SafeArea(child: DV.Auth.${page.widget}(${page.key == 'signIn' || page.key == 'signUp' ? "from: state.uri.queryParameters['from']" : page.key == 'verifyEmail' || page.key == 'resetPassword' ? 'query: state.uri.query' : ''}))),
      ),
    ),''')
        .join('\n');
    // Where the gate sends somebody signed out: the sign-in page's path,
    // whether generated or the application's own at that path.
    final signInPage = accountPages.where((page) => page.key == 'signIn');
    final signInRouteAssignment = signInPage.isEmpty
        ? ''
        : "\n  dvSignInRoute = '${esc(signInPage.first.path)}';";
    final Object? authConfig = dv['auth'];
    // dartvel.auth.forgotPassword: the application's own reset page, which
    // the sign-in form links to under the password field.
    final Object? forgotPassword = authConfig is Map ? authConfig['forgotPassword'] : null;
    if (forgotPassword != null && (forgotPassword is! String || !forgotPassword.startsWith('/'))) {
      throw StateError('dartvel.auth.forgotPassword must be a path starting with "/", not "$forgotPassword".');
    }
    final authPageLinks = '  DV.Auth.configurePageRoutes(\n'
        '${accountPages.where((page) => page.key == 'signIn' || page.key == 'signUp').map((page) => "    ${page.key}: DVRouteTarget('${esc(page.path)}'),\n").join()}'
        '${forgotPassword is String ? "    forgotPassword: DVRouteTarget('${esc(forgotPassword)}'),\n" : accountPages.any((page) => page.key == 'forgotPassword') ? "    forgotPassword: DVRouteTarget('${esc(accountPages.firstWhere((page) => page.key == 'forgotPassword').path)}'),\n" : ''}'
        '  );';
    final Object? pwaConfig = dv['pwa'];
    String? authText(Object? value, String key) {
      if (value == null) return null;
      if (value is! String || value.trim().isEmpty) {
        throw StateError('$key must be a non-empty string.');
      }
      return value;
    }
    // The identity the app already declares, so its account pages are its
    // own with nothing new to write (owner, 24 Dec 2026: "the same generic
    // login screen ... in all the apps"). The short name is the brand: the
    // long one is an install prompt or a store listing.
    String? declared(Object? section, String key) {
      final Object? value = section is Map ? section[key] : null;
      return value is String && value.trim().isNotEmpty ? value.trim() : null;
    }
    final Object? seoConfig = dv['seo'];
    final String readableName = pkgName
        .split(RegExp(r'[_\-\s]+'))
        .where((String word) => word.isNotEmpty)
        .map((String word) => word[0].toUpperCase() + word.substring(1))
        .join(' ');
    // `dartvel create` writes the package name with spaces as seo.siteName:
    // that is a placeholder, not a brand.
    final String? declaredSiteName = declared(seoConfig, 'siteName');
    final String? brandSiteName =
        declaredSiteName == null || declaredSiteName == pkgName.replaceAll('_', ' ') ? null : declaredSiteName;
    final authName = declared(pwaConfig, 'shortName') ??
        authText(pwaConfig is Map ? pwaConfig['name'] : null, 'dartvel.pwa.name') ??
        brandSiteName ??
        readableName;
    final authTagline = authText(authConfig is Map ? authConfig['tagline'] : null,
        'dartvel.auth.tagline');
    String? pubspecDescription() {
      final File pubspec = File(p.join(root, 'pubspec.yaml'));
      if (!pubspec.existsSync()) return null;
      try {
        final Object? doc = loadYaml(pubspec.readAsStringSync());
        return declared(doc, 'description');
      } on YamlException {
        return null;
      }
    }
    // Template text from `dartvel create` and `flutter create` is nobody's
    // description of their app.
    bool placeholder(String text) => RegExp(
            r'^(A new (Dartvel|Flutter) (project|application)|A Dartvel application)\.?$',
            caseSensitive: false)
        .hasMatch(text);
    final String? authDescription = <String?>[declared(pwaConfig, 'description'), pubspecDescription()]
        .whereType<String>()
        .where((String text) => !placeholder(text) && text != authTagline)
        .firstOrNull;
    final authIcon = authText(pwaConfig is Map ? pwaConfig['icon'] : null,
        'dartvel.pwa.icon');
    final authHero = authText(authConfig is Map ? authConfig['heroImage'] : null,
        'dartvel.auth.heroImage');
    final authColor = authText(authConfig is Map ? authConfig['brandPanelColor'] : null,
        'dartvel.auth.brandPanelColor');
    if (authColor != null && !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(authColor)) {
      throw StateError('dartvel.auth.brandPanelColor must be a #RRGGBB color.');
    }
    // The theme colour the install prompt and the browser bar already use,
    // when it is a plain #RRGGBB and not Flutter's template blue.
    final String? themeColor = declared(pwaConfig, 'themeColor');
    final String? panelColor = authColor ??
        (themeColor != null &&
                RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(themeColor) &&
                themeColor.toUpperCase() != '#0175C2'
            ? themeColor
            : null);
    final Object? landing = authConfig is Map ? authConfig['landing'] : null;
    if (landing != null && (landing is! String || !landing.startsWith('/'))) {
      throw StateError('dartvel.auth.landing must be a path starting with "/", not "$landing".');
    }
    final String landingAssignment = landing is String ? "\n  dvLandingRoute = '${esc(landing)}';" : '';
    final authAppearance = '''  DV.Auth.installDefaultAppearance(const DVAuthAppearance(
    name: '${esc(authName)}',
${authTagline == null ? '' : "    tagline: '${esc(authTagline)}',\n"}${authDescription == null ? '' : "    description: '${esc(authDescription)}',\n"}${authIcon == null ? '' : "    icon: '${esc(authIcon)}',\n"}${authHero == null ? '' : "    heroImage: '${esc(authHero)}',\n"}${panelColor == null ? '' : '    brandPanelColor: Color(0xFF${panelColor.substring(1).toUpperCase()}),\n'}  ));$landingAssignment''';
    final String motionInstall = dvMotionInstallSource(dv['motion']);
    final accountEntriesSrc = accountPages.isEmpty
        ? '<DVAccountPageEntry>[]'
        : '<DVAccountPageEntry>[\n${accountPages.where((page) => page.listed).map((page) => "  DVAccountPageEntry(DVAccountPage.${page.key}, DVRouteTarget('${esc(page.path)}')),").join('\n')}\n]';

    // Studio: routes of this application at dartvel.admin's mount, not an
    // application of its own. Compiled in only by a build that serves Studio
    // -- dartvel build web-server passes the define -- so a static export, a
    // phone or a desktop build tree-shakes the branch and carries none of
    // it. Not generated at all when the application turned Studio off.
    final String? studioMount = dvStudioRouteMount(dv);
    // A documentation site behind Studio sends a signed-out reader to
    // Studio's sign-in, which then brings them back to the page they wanted.
    final DVDocsMount docsMount = dvDocsMount(dv);
    final String signInReturns = docsMount.enabled && docsMount.requiresAuth
        ? ", signInReturns: <String>['${esc(docsMount.path)}']"
        : '';
    // The splash the web page shows, which Studio carries on showing while
    // its own code loads: its first frame would otherwise be an empty page.
    final String studioSplash = studioMount == null ? '' : _studioSplashArg(dv, root);
    final String studioRoutesSrc = studioMount == null
        ? ''
        : '''
    if (const bool.fromEnvironment('$dvStudioDefine'))
      ...dvStudioRoutes(mount: '${esc(studioMount)}', title: '${esc('Studio · $pkgName')}'$signInReturns, view: dartvelPagePreview$studioSplash),''';

    final allRoutes = dvJoinRouteBlocks(<String>[
      routesSrc,
      studioRoutesSrc,
      modelRoutesSrc,
      homeWidgetRoutesSrc,
      moduleRoutesSrc,
      oauthConsentRouteSrc,
      secondFactorRouteSrc,
      errorRoutesSrc,
      accountRoutesSrc,
    ]);
    // Config routes after the generated ones; dvOrderGoRoutes decides where
    // each is matched. The root guard is the application's, so it covers
    // them as it covers every page.
    final String? rootGuard = guardMapByDir[pagesDir];
    final allRoutesWithConfig = dvJoinRouteBlocks(<String>[
      allRoutes,
      if (config.exists)
        '''
    ...dvConfigRoutes(
      dv_config.routes,
      seo: _defaultSeo,
      transition: _projectDefaultTransition,
${rootGuard == null ? '' : '      inheritedRedirect: $rootGuard.guard,\n'}    ),''',
    ]);

    final generatedPageWidgets = pageEntries.map((e) {
      final DVFunctionBody? pageBody = e.body;
      final String buildReturn;
      if (pageBody == null) {
        buildReturn =
            '  return ${e.isFunctional ? 'p${e.importIndex}.${e.publicName}(context)' : 'p${e.importIndex}.${e.publicName}()'};';
      } else {
        // The body is in the page's own deferred library; see
        // _pageBodyLibrary. Called here, never copied, so nothing it builds is
        // reachable from the router.
        buildReturn = '  return p${e.importIndex}.dvPageBody(context);';
      }
      final sourceDoc = e.expressionBody == null
          ? '/// Deferred generated widget wrapper for [p${e.importIndex}.${e.publicName}].'
          : '/// Deferred generated widget wrapper for a private @DVPage input.';
      return '''
$sourceDoc
class ${e.generatedWidget} extends DartvelPage {
  const ${e.generatedWidget}({super.key});

  static Future<void>? _libraryFuture;
  static bool _libraryLoaded = false;

  /// Registered so a test can drop the cache.
  ///
  /// Caching is right in production: the library loads once. In a widget test
  /// each case runs in its own FakeAsync zone, so a future cached by the
  /// first test has its callbacks scheduled in a zone that no longer exists
  /// -- every later test then waits on a future that never delivers and the
  /// page sits on its loading state. Call dvResetDeferredPages() in setUp.
  static final void Function() _resetRegistration =
      dvRegisterDeferredPageReset(() {
        _libraryFuture = null;
        _libraryLoaded = false;
      });

  static Future<void> loadLibrary() {
    // Touched so the static is initialised: a lazy static in Dart is not
    // evaluated until it is read, and a registration nothing reads never
    // happens.
    _resetRegistration;
    return _libraryFuture ??= p${e.importIndex}.loadLibrary().then((_) {
      _libraryLoaded = true;
    });
  }

  @override
  DVPageScaffoldSpec get pageScaffold => ${e.pageScaffold};
${_pageSeoPropsSource(e) == null ? '' : '''
  /// What `@DVPage(description:, image:, card:)` say about this page. The
  /// route puts them under the page's own props and over the app's
  /// defaults, field by field, so a page that computes one still wins, and
  /// the static build writes them into this route's meta tags and card.
  @override
  SeoProps buildWebSeo(
    Map<String, String> params,
    Map<String, String> query,
  ) =>
      ${_pageSeoPropsSource(e)};
'''}
${e.isFunctional && e.serverState != null ? '''  /// The page's code, then its server state: the client function
  /// `@DVFunctionalWidget(initServerState:)` names. The page reads the result
  /// as `context.serverState`.
  @override
  Future<Object?> loadData(
    Map<String, String> params,
    Map<String, String> query,
  ) {
    return loadLibrary().then((_) => dvServerState.${e.serverState}());
  }
''' : e.isFunctional ? '''  @override
  Future<Object?> loadData(
    Map<String, String> params,
    Map<String, String> query,
  ) {
    if (_libraryLoaded) return SynchronousFuture<Object?>(null);
    return loadLibrary().then((_) => null);
  }
''' : '''  @override
  Future<Object?> loadData(
    Map<String, String> params,
    Map<String, String> query,
  ) async {
    await loadLibrary();
    // Its server state when it declares one (`initServerState()`, typed by
    // DVClassWidget<T>), else the deprecated loadData.
    final page = p${e.importIndex}.${e.publicName}();
    return page.initServerState() ?? page.loadData(params, query);
  }

  @override
  PageTransitionSpec get transition => const PageTransitionSpec();
'''}
  @override
  Widget build(BuildContext context) {
    // FutureBuilder waits for a frame even for an already completed future.
    // The route loader already loaded this library before revealing the page.
    if (_libraryLoaded) {
$buildReturn
    }
    return FutureBuilder<void>(
      future: loadLibrary(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const DvDefaultError();
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const DvDefaultLoading();
        }
${buildReturn.split('\n').map((line) => '        $line').join('\n')}
      },
    );
  }
}
''';
    }).join('\n');

    // Global redirect builder from routingRedirects + normalization
    final sbRedirect = StringBuffer();
    sbRedirect.writeln(
      'String? _globalRedirect(BuildContext context, GoRouterState state) {',
    );
    sbRedirect.writeln('  final path = state.uri.path;');
    // A running kiosk answers first. routes.allow parsed, doctor read it and
    // DV-KIOSK-006 was registered for a route being blocked -- and nothing
    // blocked one, so a kiosk declaring allow: [/welcome, /order/**] served
    // /admin to anyone who could ask for it. The specification names who
    // can: deep links, notifications and OS intents are honoured only within
    // the allow list, and this redirect is the one place that sees all of
    // them along with every in-app navigation.
    //
    // Emitted for every project rather than only for a kiosk one. Whether a
    // kiosk is holding is a fact about the running process, not the build:
    // a kiosk window carries its own policy, and staff mode lifts the list
    // while the same binary runs. It returns null when nothing holds.
    sbRedirect.writeln('  final kioskRoute = dvKioskRouteRedirect(path);');
    sbRedirect.writeln('  if (kioskRoute != null) return kioskRoute;');
    // A module switched off at runtime keeps its routes in the build; its
    // pages answer not found until it is switched on again, as the server
    // answers them, so a link or the back button cannot reach one.
    sbRedirect.writeln(
        '  if (dvModuleRegistry.disabledOwnerOf(path, dartvelModuleRouteOwners) != null) {');
    sbRedirect.writeln("    return '/404';");
    sbRedirect.writeln('  }');
    // A browser extension opens its page as /index.html, and so does anyone
    // who lands on a static host's file directly. Without this the router
    // treats it as a route nobody declared and shows its own 404 -- which is
    // what a Dartvel extension did in Firefox, on top of a working engine.
    sbRedirect.writeln("  if (path == '/index.html') return '/';");
    sbRedirect.writeln("  if (path.endsWith('/index.html')) {");
    sbRedirect.writeln(
        "    return state.uri.replace(path: path.substring(0, "
        "path.length - 'index.html'.length - 1)).toString();");
    sbRedirect.writeln('  }');
    if (normalizeTrailing) {
      sbRedirect.writeln("  if (path.length > 1 && path.endsWith('/')) {");
      sbRedirect.writeln(
        '    final newUri = state.uri.replace(path: path.substring(0, path.length - 1));',
      );
      sbRedirect.writeln('    return newUri.toString();');
      sbRedirect.writeln('  }');
    }
    if (redirects.isNotEmpty) {
      for (final r in redirects) {
        final from = r['from']!;
        final to = r['to']!;
        final regex = RouteUtils.patternToRegex(from);
        sbRedirect.writeln('  { final re = RegExp(r"$regex");');
        sbRedirect.writeln('  final m = re.firstMatch(path);');
        sbRedirect.writeln('  if (m != null) {');
        final toEsc = to.replaceAll('"', '\\"');
        sbRedirect.writeln(
          '    final newPath = "$toEsc".replaceAllMapped(RegExp(r":([a-zA-Z0-9_]+)"), (mm) => m.namedGroup(mm.group(1)!) ?? "");',
        );
        sbRedirect.writeln(
          '    final newUri = state.uri.replace(path: newPath);',
        );
        sbRedirect.writeln('    return newUri.toString();');
        sbRedirect.writeln('  } }');
      }
    }
    // Last, so a path with a redirect or a trailing slash of its own is sent
    // there rather than to the not-found page. Asked through a helper that
    // checks whether anything matched: go_router never sets state.error on
    // the state a top-level redirect receives, and a check on it was how
    // this setting came to be generated and never applied.
    if (notFoundRedirect.isNotEmpty) {
      sbRedirect.writeln(
        "  final notFound = dvNotFoundRedirect(state, '${esc(notFoundRedirect)}');",
      );
      sbRedirect.writeln('  if (notFound != null) return notFound;');
    }
    sbRedirect.writeln('  return null;');
    sbRedirect.writeln('}');

    final String startRoutesSource = <String>[
      '',
      '/// The page each installed target opens on (dartvel.startRoutes). A web',
      "/// page opens where the browser's address says.",
      'const Map<String, String> _dartvelStartRoutes = <String, String>{'
          '${startRoutes.entries.map((MapEntry<String, String> e) => "'${e.key}': '${e.value}'").join(', ')}};',
    ].join('\n');

    final String autoRouteSource = autoRoute
        ? r'''

/// This application's pages for a host on auto_route, followed by the
/// host's own [existing] routes:
/// `List<AutoRoute> get routes => dartvelAutoRoutes(at: '/app', existing: [...])`.
///
/// One route per Dartvel path under [at], listed first, so Dartvel's page
/// wins on its own paths and every other path is matched by [existing] as
/// before. Dartvel's routes run in a router of their own under [at], with
/// their own guards;
/// `context.router.pushPath(dvHostedPath(DVRoutes.about.path, at: '/app'))`
/// opens one by its typed route.
List<auto_route.AutoRoute> dartvelAutoRoutes({
  String at = '/app',
  List<auto_route.AutoRoute> existing = const <auto_route.AutoRoute>[],
  List<String> arguments = const <String>[],
}) {
  final List<RouteBase> routes = _dartvelHosted(arguments);
  // auto_route names a route after its page, and refuses two with one name,
  // so each Dartvel path has a page of its own, all building the one host.
  auto_route.PageInfo page(String path) => auto_route.PageInfo(
        'Dartvel:$path',
        builder: (auto_route.RouteData data) {
          final Map<String, dynamic> query = data.queryParams.rawMap;
          final Uri uri = Uri(
            path: data.match,
            queryParameters: query.isEmpty
                ? null
                : <String, String>{
                    for (final MapEntry<String, dynamic> e in query.entries)
                      e.key: '${e.value}',
                  },
          );
          return DVHostedPage(
            location: dvHostedLocation(uri.toString(), routes, at: at) ?? '/',
            routes: routes,
            at: at,
          );
        },
      );
  return <auto_route.AutoRoute>[
    for (final String path in <String>{...dvRoutePaths(routes)})
      auto_route.AutoRoute(
        page: page(path),
        path: dvHostedPath(path, at: at),
      ),
    ...existing,
  ];
}'''
        : '';
    // DVRoutes again, in a file with no Flutter in it, for the server
    // barrel (dartvel_server.dart): a page's data function redirecting to a
    // typed route names routes as the app does. The two barrels are never
    // imported together (their data models already share names).
    String routesClassSource = '';
    final router = '''
// GENERATED – do not edit.
// ignore_for_file: unnecessary_import, unused_import, prefer_const_constructors${hideModels.isEmpty ? '' : ', $dvUndefinedHiddenName'}
$imports

const _defaultSeo = SeoProps(
  siteName: '${esc(seoSiteName)}',
  title: '${esc(seoTitle)}',
  description: '${esc(seoDesc)}',
  imageUrl: '${esc(seoImage)}',
  twitterHandle: '${esc(seoTwitter)}',$globalCardSrc
);

const _projectDefaultTransition = PageTransitionSpec(
  type: ${transitionEnum(defaultTransition)},
  duration: Duration(milliseconds: $durationMs),
  curve: ${curveExpr(curve)},
);

${sbRedirect.toString()}

$generatedPageWidgets

/// Creates the GoRouter instance for Dartvel routing.
/// The page routes this router refuses without a guard passing.
///
/// Read by the build to keep private routes out of sitemap.xml, and
/// available to an application that wants to hide a link it would not be
/// allowed to follow.
const List<String> dartvelGuardedRoutes = $guardedRoutesSrc;

/// Routes opting out of shared server HTML caching.
const List<String> dartvelUncachedRoutes = $uncachedRoutesSrc;

/// The prebuilt account pages this application serves, where
/// `dartvel.auth.pages` put them, for its own navigation.
///
/// `DVAccountPages.visible(dartvelAccountPages, signedIn: ...)` is what a
/// menu offers: a signed-out person is not offered a page that only sends
/// them to sign in.
const List<DVAccountPageEntry> dartvelAccountPages = $accountEntriesSrc;

/// What each page's `@DVPage(sitemap: ...)` said about how it should be
/// crawled, by route.
///
/// Read by the build that writes sitemap.xml. A route that is not here said
/// nothing, and takes the project's defaults.
const Map<String, DVPageSitemap> dartvelSitemapEntries = $sitemapEntriesSrc;

/// Every generated page's deferred-library loader.
///
/// A widget test runs in fake time and, on Flutter 3.50, a deferred load
/// finishes in real time, so a page a test pumps without loading it first
/// never leaves its loading state. test/flutter_test_config.dart, which
/// `dartvel routes` writes when the application has none, loads them all in
/// real time before each test file.
const List<Future<void> Function()> dartvelDeferredPageLoaders = <Future<void> Function()>[
$deferredPageLoadersSrc];
$hostsTableSrc
/// What the routes need before the first one is built, whichever router
/// they end up in.
void _dartvelSetUp(List<String> arguments) {
  configureDartvelRuntime(arguments: arguments);
  // What was made in Studio and committed, for a route nothing else has --
  // an application with no server to ask still ships it.
  DVPageStore.bundled = dartvelStudioDocuments;
  // What each route can fetch and show before you go there, so DVNavLink can
  // preload a destination on hover and preview it on a rest. The link cannot
  // know how to build a route; the router does.
$routeCapabilities
$signInRouteAssignment
$authPageLinks
$authAppearance
$motionInstall$semanticsCall
$pageMiddlewareInstall
$hostsInstall
}

/// Every route this application serves, in one list ordered so a static
/// route is matched before a parameter route that would hide it, whichever
/// source either came from.
List<RouteBase> _dartvelRouteList() => dvOrderGoRoutes(<RouteBase>[
$allRoutesWithConfig
    ]);

/// This application's routes, for an application that keeps its own
/// GoRouter: `GoRouter(routes: [...hostRoutes, ...dartvelRoutes(at: '/app')])`,
/// then `DVNavigation.attach(router)`.
///
/// [at] is `/` to sit beside the host's routes, or a prefix to sit under.
/// DV.Navigation places Dartvel's targets under it and leaves the host's
/// paths alone. The host's router keeps its own top-level redirect, error
/// page and URL strategy; the ones createDartvelRouter sets are not applied.
List<RouteBase> dartvelRoutes({String at = '/', List<String> arguments = const <String>[]}) {
  _dartvelSetUp(arguments);
  return dvMountRoutes(_dartvelRouteList(), at: at);
}

bool _dartvelHostSetUp = false;
List<RouteBase>? _dartvelHostRoutes;

/// This application's routes for a host that routes some other way, set up
/// once however many of its pages the host builds.
List<RouteBase> _dartvelHosted(List<String> arguments) {
  if (!_dartvelHostSetUp) {
    _dartvelHostSetUp = true;
    _dartvelSetUp(arguments);
  }
  return _dartvelHostRoutes ??= _dartvelRouteList();
}

/// This application's pages for a host on Navigator 1.0:
/// `onGenerateRoute: (s) => dartvelOnGenerateRoute(s, at: '/app') ?? hostRoute(s)`.
/// Null for a name that is not one of these pages under [at], so the host
/// answers its own. `Navigator.pushNamed(context, dvHostedPath(DVRoutes.about.path, at: '/app'))`
/// opens one by its typed route.
dv_nav.Route<Object?>? dartvelOnGenerateRoute(dv_nav.RouteSettings settings,
        {String at = '/', List<String> arguments = const <String>[]}) =>
    dvOnGenerateRoute(settings, _dartvelHosted(arguments), at: at);

/// For a host on Navigator 1.0: its own [existing] `onGenerateRoute`, with
/// these pages under [at] answered first.
/// `MaterialApp(onGenerateRoute: dartvelRouteFactory(at: '/app', existing: myRoutes))`.
/// Every name that is not one of these pages, with its arguments, is
/// [existing]'s.
dv_nav.RouteFactory dartvelRouteFactory({
  String at = '/',
  dv_nav.RouteFactory? existing,
  List<String> arguments = const <String>[],
}) =>
    dvRouteFactory(_dartvelHosted(arguments), at: at, existing: existing);

/// For a host on go_router: one GoRouter with these pages mounted at [at]
/// and the host's own [existing] routes beside them.
/// `MaterialApp.router(routerConfig: dartvelGoRouter(at: '/app', existing: myRoutes, redirect: myRedirect))`.
/// On a path both declare, Dartvel's page wins; the host's [redirect] is
/// asked about the host's own paths only, and DV.Navigation is attached.
GoRouter dartvelGoRouter({
  String at = '/',
  List<RouteBase> existing = const <RouteBase>[],
  GoRouterRedirect? redirect,
  String? initialLocation,
  GoRouterWidgetBuilder? errorBuilder,
  List<String> arguments = const <String>[],
}) {
  _dartvelSetUp(arguments);
  return dvGoRouter(
    _dartvelRouteList(),
    at: at,
    existing: existing,
    redirect: redirect,
    initialLocation: initialLocation,
    errorBuilder: errorBuilder,
  );
}

/// For a host on Navigator 2.0: every one of this application's routes,
/// mounted at [at], as entries for the host's own route table -- spread them
/// in beside the host's:
/// `final table = <DVNavigatorRoute>[...hostRoutes, ...dartvelNavigator2_0Routes(at: '/app', onLocationChanged: go)];`
/// then `Navigator(pages: [homePage, ...dvNavigatorPages(location, table)])`
/// in the host's RouterDelegate, which keeps the location and the stack.
/// Guards, parameters, query, not-found under the mount and back behave as
/// in a Dartvel app; [onLocationChanged] is told where somebody navigated
/// inside Dartvel, so the delegate keeps the address bar in step.
List<DVNavigatorRoute> dartvelNavigator2_0Routes({
  String at = '/',
  ValueChanged<Uri>? onLocationChanged,
  List<String> arguments = const <String>[],
}) =>
    dvNavigator2Routes(
      _dartvelHosted(arguments),
      at: at,
      onLocationChanged: onLocationChanged,
    );

/// For `MaterialApp.router` and `CupertinoApp.router`: the host's own
/// [existing] RouterConfig composed with these pages under [at].
/// `MaterialApp.router(routerConfig: dartvelRouterConfig(at: '/app', existing: myConfig))`.
/// A location that is one of these pages is Dartvel's; any other is parsed
/// and shown by [existing], in its own configuration type. With no
/// [existing] this is the application's own router.
RouterConfig<Object> dartvelRouterConfig<T extends Object>({
  String at = '/',
  RouterConfig<T>? existing,
  List<String> arguments = const <String>[],
}) {
  if (existing == null && at == '/') {
    return createDartvelRouter(arguments: arguments);
  }
  return dvRouterConfig<T>(_dartvelHosted(arguments), at: at, existing: existing);
}
$autoRouteSource
$startRoutesSource

GoRouter createDartvelRouter({List<String> arguments = const <String>[]}) {
  _dartvelSetUp(arguments);
  // This application owns the router, so nothing is mounted under a prefix.
  dvResetMount();
  // Path URLs on the web, not the hash Flutter defaults to.
  //
  // Without this, /docs never reaches the router: the browser asks for the
  // page, the app boots, and the router sees only "/" -- so every deep link
  // renders the home page and every URL grows a #. For a site that is fatal
  // rather than untidy, because a crawler indexes /#/docs as /, and a shared
  // link opens the wrong page.
  //
  // It needs the server to serve index.html for unknown paths, which is what
  // the .htaccess and dartvel deploy configuration do.
  dvUsePathUrlStrategy();
  // A DVRouter rather than a GoRouter: while the first location's guards
  // are still deciding, it paints a pending view where go_router paints
  // nothing, so a deep link onto a guarded page is never a blank screen.
  final router = DVRouter(
    initialLocation: dvStartRoute(_dartvelStartRoutes),
    // Every address no page claims, last: a page made in Studio is a page of
    // the site, with its layouts, its shell and the router state they read.
    routes: <RouteBase>[..._dartvelRouteList(), dvStudioPagesRoute(frame: _dartvelStoredFrame)],
    redirect: _globalRedirect,
    // What the Studio pages route above does not reach -- an address the
    // router could not parse -- is still looked up in the store, and is
    // otherwise not found.
    errorBuilder: (BuildContext context, GoRouterState state) =>
        DVStudioPageRoute(state.uri.path),
  );
  // DV.Navigation is used from callbacks with no BuildContext, so it needs the
  // live router rather than looking one up from the widget tree.
  DVNavigation.attach(router);

  // Anchors in the semantics tree are real anchors -- what a crawler follows
  // and what a screen reader announces -- and also what the browser navigates
  // natively, tearing the document down and rebuilding the whole application
  // to move between two routes. Intercepted so an in-app link pushes the
  // route instead. Anything that is not an in-app link is left to the
  // browser, which is the only correct default.
  dvInterceptLinkNavigation(router.go);

  // Without this DVLinkOpener has no implementation, so DVNavLink.external
  // and every middle-click silently do nothing -- which looks exactly like a
  // link that works.
  DVLinkOpener.install(dvOpenUrl,
      browserFollowsAnchors: dvBrowserFollowsAnchors);
  return router;
}

${(() {
      final sbRoutes = StringBuffer();
      sbRoutes.writeln(
          '/// Strongly typed route targets for type-safe navigation.');
      sbRoutes.writeln('class DVRoutes {');
      final claimed = <String, String>{};
      for (final e in pageEntries) {
        final routePath = e.route;
        final cleanPath = routePath.replaceAll(RegExp(r'/:[A-Za-z0-9_]+'), '');
        final name = pageTargetNames[routePath]!;

        final paramRegex = RegExp(r':([A-Za-z0-9_]+)');
        final params =
            paramRegex.allMatches(routePath).map((m) => m.group(1)!).toList();

        // Two routes reducing to one identifier emit the same member twice,
        // which fails to compile with no indication of which routes collided.
        claimed[name] = routePath;

        // The name this target had before it was camel-cased, kept for one
        // release so code already written against it still compiles. It is
        // the name the lint rejects, hence the ignore beside it.
        // Only for a name derived from the path: a detail page named beside its
        // list has no older name, and the path-derived one is the list's.
        final legacy = name == _routeTargetName(cleanPath)
            ? _legacyRouteTargetName(cleanPath)
            : name;
        if (params.isEmpty) {
          sbRoutes
              .writeln("  static const $name = DVRouteTarget('$routePath');");
          if (legacy != name) {
            sbRoutes
              ..writeln("  @Deprecated('Use DVRoutes.$name.')")
              ..writeln('  // ignore: constant_identifier_names')
              ..writeln('  static const $legacy = $name;');
          }
        } else {
          final funcParams = params.map((p) => "required String $p").join(', ');
          var interpPath = routePath;
          for (final p in params) {
            interpPath = interpPath.replaceFirst(':$p', '\$$p');
          }
          sbRoutes.writeln(
              "  static DVRouteTarget $name({$funcParams}) => DVRouteTarget('$interpPath');");
          if (legacy != name) {
            final forwarded = params.map((p) => '$p: $p').join(', ');
            sbRoutes
              ..writeln("  @Deprecated('Use DVRoutes.$name.')")
              ..writeln('  // ignore: non_constant_identifier_names')
              ..writeln(
                  '  static DVRouteTarget $legacy({$funcParams}) => $name($forwarded);');
          }
        }
      }
      // Config routes, on the same class: one typed surface whichever source
      // a route came from.
      for (final DVConfigRoute r in config.routes) {
        final params = RegExp(r':([A-Za-z0-9_]+)')
            .allMatches(r.path)
            .map((m) => m.group(1)!)
            .toList();
        final name = r.name ??
            _routeTargetName(r.path.replaceAll(RegExp(r'/:[A-Za-z0-9_]+'), ''));
        final previous = claimed[name];
        if (previous != null) {
          throw StateError(
            'DV-ROUTE-002: $previous and ${r.path} (${r.source}) both generate '
            'DVRoutes.$name. Give the config route a name: of its own, '
            "such as name: '${name}Detail'.",
          );
        }
        claimed[name] = r.path;
        if (params.isEmpty) {
          sbRoutes.writeln("  static const $name = DVRouteTarget('${r.path}');");
        } else {
          var interpPath = r.path;
          for (final p in params) {
            interpPath = interpPath.replaceFirst(':$p', '\$$p');
          }
          sbRoutes.writeln(
              "  static DVRouteTarget $name({${params.map((p) => 'required String $p').join(', ')}}) => DVRouteTarget('$interpPath');");
        }
      }
      sbRoutes.writeln('}');
      routesClassSource = sbRoutes.toString();
      // A manifest as well as the typed targets: DVRoutes is static consts,
      // which nothing can enumerate, so the admin's route explorer would have
      // no way to ask what routes exist.
      sbRoutes.writeln();
      sbRoutes.writeln('/// Every generated route, for tools that need to');
      sbRoutes.writeln('/// enumerate them rather than navigate to one.');
      sbRoutes.writeln(
          'const List<DVRouteInfo> dartvelRouteManifest = <DVRouteInfo>[');
      for (final e in pageEntries) {
        final params = RegExp(r':([A-Za-z0-9_]+)')
            .allMatches(e.route)
            .map((m) => "'${m.group(1)!}'")
            .join(', ');
        sbRoutes.writeln('  DVRouteInfo(');
        sbRoutes.writeln("    path: '${e.route}',");
        sbRoutes.writeln("    page: '${e.publicName}',");
        sbRoutes.writeln("    directory: '${e.directory}',");
        sbRoutes.writeln('    parameters: <String>[$params],');
        sbRoutes.writeln('  ),');
      }
      // A mounted module's pages are the parent's routes too: a sitemap, a
      // route explorer and the web server's manifest all read this list, and
      // a route missing from it is a page nothing knows the parent serves.
      for (final DVModuleMount m in modules) {
        for (final DVModuleRoute r in m.routes) {
          final params = RegExp(r':([A-Za-z0-9_]+)')
              .allMatches(r.mounted)
              .map((match) => "'${match.group(1)!}'")
              .join(', ');
          sbRoutes.writeln('  DVRouteInfo(');
          sbRoutes.writeln("    path: '${r.mounted}',");
          sbRoutes.writeln("    page: '${r.widget}',");
          sbRoutes.writeln("    directory: '${m.sourcePath}',");
          sbRoutes.writeln('    parameters: <String>[$params],');
          sbRoutes.writeln("    module: '${m.id}',");
          if (m.location != null) {
            // A federated module's pages are not in this artifact. Listed
            // without saying where they are, a sitemap would point a crawler
            // at a path this application answers with its own not-found page.
            sbRoutes.writeln("    location: '${m.location}',");
          }
          sbRoutes.writeln('  ),');
        }
      }
      for (final DVConfigRoute r in config.routes) {
        final params = RegExp(r':([A-Za-z0-9_]+)')
            .allMatches(r.path)
            .map((match) => "'${match.group(1)!}'")
            .join(', ');
        sbRoutes.writeln('  DVRouteInfo(');
        sbRoutes.writeln("    path: '${r.path}',");
        sbRoutes.writeln("    page: '${r.name ?? r.path}',");
        sbRoutes.writeln("    directory: '${config.file}',");
        sbRoutes.writeln('    parameters: <String>[$params],');
        sbRoutes.writeln('  ),');
      }
      sbRoutes.writeln('];');
      // Each page's view, which its route and Studio's canvas both draw it
      // with; then the preview Studio calls them through.
      sbRoutes.writeln();
      for (final e in pageEntries) {
        sbRoutes.write(pageViewSrc(e));
        sbRoutes.writeln();
      }
      sbRoutes.writeln('/// A page Studio serves at an address the application has no page at,');
      sbRoutes.writeln('/// in the frame every page of the application has: the root layouts,');
      sbRoutes.writeln('/// unless [layout] is false, and the page shell.');
      sbRoutes.writeln('Widget _dartvelStoredFrame(Widget document, {bool layout = true}) => DVPageShell(');
      sbRoutes.writeln('      spec: const DVPageScaffoldSpec(),');
      sbRoutes.writeln('      child: layout ? ${wrapWithLayouts(pagesDir, 'document')} : document,');
      sbRoutes.writeln('    );');
      sbRoutes.writeln();
      sbRoutes.writeln('/// The page at [path] as its route draws it, for Studio\'s canvas: the');
      sbRoutes.writeln('/// page itself, or [content] -- what Studio is editing -- in its place,');
      sbRoutes.writeln('/// inside the same layouts and shell. Null for a path with parameters,');
      sbRoutes.writeln('/// or an address with no page and nothing to put there.');
      sbRoutes.writeln('Widget? dartvelPagePreview(String path, {Widget? content, bool layout = true}) {');
      sbRoutes.writeln('  return switch (path) {');
      for (final e in pageEntries) {
        if (e.route.contains(':')) continue;
        sbRoutes.writeln("    '${e.route}' => _dvView${e.generatedWidget}(const <String, String>{}, const <String, String>{}, content ?? const ${e.generatedWidget}(), layout: layout),");
      }
      sbRoutes.writeln('    _ => content == null ? null : _dartvelStoredFrame(content, layout: layout),');
      sbRoutes.writeln('  };');
      sbRoutes.writeln('}');
      sbRoutes.writeln();
      sbRoutes.writeln('/// This project\'s page at [pattern] as its own route draws it -- route');
      sbRoutes.writeln('/// state, data, SEO, layouts and shell -- for an application that mounts');
      sbRoutes.writeln('/// it as a module. [params] and [query] reach the page as');
      sbRoutes.writeln('/// context.dvParams and context.dvQuery; [outerLayout] puts the parent\'s');
      sbRoutes.writeln('/// layouts inside the shell. Null for a pattern with no page here.');
      sbRoutes.writeln('Widget? dartvelModulePage(String pattern, Map<String, String> params, Map<String, String> query, {Widget Function(Widget child)? outerLayout}) {');
      sbRoutes.writeln('  return switch (pattern) {');
      for (final e in pageEntries) {
        sbRoutes.writeln("    '${e.route}' => _dvView${e.generatedWidget}(params, query, const ${e.generatedWidget}(), outerLayout: outerLayout),");
      }
      sbRoutes.writeln('    _ => null,');
      sbRoutes.writeln('  };');
      sbRoutes.writeln('}');
      return sbRoutes.toString();
    })()}
''';
    File(
      p.join(libClientDir.path, 'router.g.dart'),
    ).writeAsStringSync(router);
    File(p.join(libClientDir.path, 'routes.g.dart')).writeAsStringSync(
      '// GENERATED – do not edit.\n'
      '// ignore_for_file: prefer_const_constructors\n'
      "import 'package:dartvel_core/dartvel.dart' show DVRouteTarget;\n\n"
      '$routesClassSource',
    );
    _writeTestConfig(root, pkgName);

    // Every bundled file, as DVAsset: a page names one rather than typing a
    // path, so a renamed file is a compile error.
    // Studio's documents from the project's studio/ files, bundled into
    // this build: pure Dart, so the server seeds itself from the same list.
    File(p.join(libClientDir.path, 'studio_documents.g.dart'))
        .writeAsStringSync(_studioDocumentsSource(root));

    dvGenerateAssets(root: root);
    // Every HTML file under html/, as DVWebFile, for a Dart config class's
    // platforms.web.document.
    dvWriteWebFileRefs(root);

    // The mounted modules, in two files for one reason: the registration
    // has to be loadable by the backend, which is a pure Dart server with
    // no dart:ui, and the typed route targets are DVRouteTarget, which is
    // a Flutter type. Both are written even when there are no modules,
    // because the generated runtime and the generated server both call
    // the registration unconditionally.
    File(p.join(libClientDir.path, 'modules_data.g.dart')).writeAsStringSync(
      _moduleRegistrationSource(modules: modules),
    );
    File(p.join(libClientDir.path, 'modules.g.dart')).writeAsStringSync(
      _modulesSource(modules: modules),
    );

    // What the application puts on a home screen. The list is written even
    // when it is empty; the routes above are what makes each one more than
    // a name.
    File(p.join(libClientDir.path, 'home_widgets.g.dart')).writeAsStringSync(
      _homeWidgetsSource(homeWidgets),
    );

    _generateFunctionalWidgets(
      root: root,
      pkgName: pkgName,
      hideModels: hideModels,
      outputFile: File(p.join(libClientDir.path, 'widgets.g.dart')),
    );

    // Generate config.g.dart matching pubspec.yaml configuration keys
    final dbMap = dv['database'] is YamlMap
        ? dv['database'] as YamlMap
        : YamlMap.wrap({});
    final dbProvider = (dbMap['provider'] ?? 'sqlite').toString();
    final dbPath = (dbMap['path'] ?? 'dartvel.db').toString();

    final storageMap =
        dv['storage'] is YamlMap ? dv['storage'] as YamlMap : YamlMap.wrap({});
    final storageProvider = (storageMap['provider'] ?? 'local').toString();

    final authMap =
        dv['auth'] is YamlMap ? dv['auth'] as YamlMap : YamlMap.wrap({});
    final authProviders = <String>[];
    if (authMap['providers'] is YamlList) {
      for (final p in (authMap['providers'] as YamlList)) {
        if (p != null) authProviders.add("'$p'");
      }
    }

    final aiMap = dv['ai'] is YamlMap ? dv['ai'] as YamlMap : YamlMap.wrap({});
    final aiProvider = (aiMap['provider'] ?? 'gemini').toString();

    final mtMap = dv['multiTenancy'] is YamlMap
        ? dv['multiTenancy'] as YamlMap
        : YamlMap.wrap({});
    final mtEnabled = asBool(mtMap['enabled'], false);

    final pwaMap =
        dv['pwa'] is YamlMap ? dv['pwa'] as YamlMap : YamlMap.wrap({});
    final pwaEnabled = asBool(pwaMap['enabled'], true);
    final permissionsList = <String>[];
    if (dv['permissions'] is YamlList) {
      for (final p in (dv['permissions'] as YamlList)) {
        if (p != null) permissionsList.add("'$p'");
      }
    }

    // dartvel.copyright: a block the build cannot honour stops it here, naming
    // the setting, rather than drawing a footer link to nowhere.
    final DVCopyrightConfig copyright = DVCopyrightConfig.read(dv[DVCopyrightConfig.key]);
    final Map<String, Object?>? telegramSection =
        dv['telegram'] == null ? null : dvReadRuntimeSection('telegram', dv['telegram']);
    final configContent = '''
// GENERATED CODE - DO NOT MODIFY BY HAND
${_hasKioskPolicies(dv) ? "import 'package:dartvel_flutter/dartvel_flutter.dart' show DVKioskPolicy;\n" : ''}
/// Centrally generated Dartvel configuration matching your pubspec.yaml.
class DartvelConfig {
  /// The `dartvel.telegram` section as written, for the runtime package that
  /// understands it. Public metadata only: a key that reads as a secret is
  /// refused when the pubspec is read.
  static const Map<String, Object?>? telegram = ${telegramSection == null ? 'null' : _dartLiteral(telegramSection, 2)};
  /// The database provider (e.g. sqlite, postgres, mysql).
  static const databaseProvider = '$dbProvider';
  
  /// The path to database file (if sqlite).
  static const databasePath = '$dbPath';
  
  /// The storage provider (e.g. local, s3, r2).
  static const storageProvider = '$storageProvider';
  
  /// The list of active authentication providers.
  static const authProviders = <String>[${authProviders.join(', ')}];
  
  /// The primary AI model provider.
  static const aiProvider = '$aiProvider';
  
  /// Whether multi-tenancy is active.
  static const multiTenancyEnabled = $mtEnabled;
  
  /// Whether PWA manifest & worker are enabled.
  static const pwaEnabled = $pwaEnabled;
  
  /// List of platform permissions requested.
  static const permissions = <String>[${permissionsList.join(', ')}];

  /// Who the footer's copyright line names (`dartvel.copyright.holder`, by
  /// default the app's name).
  static const String copyrightHolder = '${esc(copyright.holderOr(seoSiteName))}';

  /// Where the copyright line links (`dartvel.copyright.url`, by default /).
  static const String copyrightUrl = '${esc(copyright.href)}';

  /// The copyright link's name and tooltip (`dartvel.copyright.label`);
  /// null names it by its words.
  static const String? copyrightLabel = ${copyright.label == null ? 'null' : "'${esc(copyright.label!)}'"};
}

${_kioskPoliciesSource(dv)}${_deviceProfilesSource(dv)}
''';

    File(
      p.join(libClientDir.path, 'config.g.dart'),
    ).writeAsStringSync(configContent);

    _generateSsgBuilder(pageEntries, pageImports, root);
  }

  /// `negotiateDartvelLaunch`, which main awaits before running the app.
  ///
  /// A build that did not opt into the terminal has no decision to make and
  /// links no terminal code: the function is empty. One that did resolves
  /// from the arguments and the display -- `--tui` starts in the terminal,
  /// no display with both backends asks -- and a terminal outcome hands the
  /// process to the terminal runner beside the GUI binary.
  static String _launchNegotiationSource(
    Set<DVRenderBackend> renderBackends,
    DVRuntimePackage? terminalProvider,
  ) {
    final bool gui = renderBackends.contains(DVRenderBackend.gui);
    final bool terminal = renderBackends.contains(DVRenderBackend.terminal);
    if (!terminal) {
      return '''
/// The rendering backends this build links. GUI only: there is no decision
/// to make at launch, and no terminal code to make it with.
const Set<DVRenderSurface> dartvelLinkedSurfaces = <DVRenderSurface>{DVRenderSurface.gui};

/// Nothing to negotiate in a GUI-only build. Awaited by main so that a
/// build with the terminal linked can put a decision here.
Future<void> negotiateDartvelLaunch(List<String> arguments) async {}
''';
    }
    if (!gui) {
      // `dartvel build <desktop>-cli`. There is no GUI backend in this binary
      // and therefore no second answer, so nothing is negotiated: what happens
      // instead is that the surface gets installed.
      //
      // This is the only place in a shipped application that produces a
      // DVTerminalGraphics. Without it DV.Platform.surface reports a GUI from
      // inside a terminal and DV.Platform.terminal is null, so a layout asking
      // how many columns it has, or whether it can draw pixels, gets the wrong
      // answer or none.
      //
      // It deliberately does not reach for the terminal runner the way the
      // dual-mode build does. This binary is that runner; launching it from
      // here would look for a name with the suffix twice, or find itself.
      return '''
/// The rendering backends this build links: the terminal alone. A `-cli` or
/// `-tui` build contains no GUI backend -- not a window that stays closed.
const Set<DVRenderSurface> dartvelLinkedSurfaces = <DVRenderSurface>{DVRenderSurface.terminal};

/// Installs the terminal this application is drawing into.
///
/// Nothing to negotiate with one backend, so this asks the terminal what it
/// can do instead: its size, which is a signal and follows a resize, and
/// which graphics protocol it speaks. Both are read from the terminal in
/// front of the user rather than assumed.
Future<void> negotiateDartvelLaunch(List<String> arguments) async {
  if (kIsWeb) return;
  DV.Platform.useRenderSurface(
    DVRenderSurface.terminal,
    attached: await ${terminalProvider!.name}.${terminalProvider.terminalSurface},
  );
}
''';
    }
    return r'''
/// The rendering backends this build links: dartvel.terminal is true.
const Set<DVRenderSurface> dartvelLinkedSurfaces = <DVRenderSurface>{DVRenderSurface.gui, DVRenderSurface.terminal};

/// Decides where this launch renders, and leaves for the terminal runner
/// when that is the answer. `--tui` starts in the terminal; with no display
/// and both backends the person is asked, and the terminal runner is the
/// binary beside this one named -cli.
Future<void> negotiateDartvelLaunch(List<String> arguments) async {
  if (kIsWeb) return;
  final DVLaunchOutcome outcome = resolveLaunchSurface(
    linked: dartvelLinkedSurfaces,
    arguments: arguments,
    displayAvailable: dvDisplayAvailable(),
    interactive: stdin.hasTerminal,
  );
  switch (outcome) {
    case DVLaunchOutcome.gui:
      return;
    case DVLaunchOutcome.askToUseTerminal:
      stdout.writeln(dvTerminalFallbackPrompt);
      final String answer = (stdin.readLineSync() ?? '').trim().toLowerCase();
      if (answer.startsWith('n')) exit(1);
      await _runTerminal(arguments);
    case DVLaunchOutcome.terminal:
      await _runTerminal(arguments);
  }
}

Future<void> _runTerminal(List<String> arguments) async {
  final String runner = dvTerminalRunnerPathFor(Platform.resolvedExecutable);
  if (!File(runner).existsSync()) {
    stderr.writeln('dartvel: no terminal runner at $runner; build it with '
        'dartvel build <desktop>-cli.');
    exit(1);
  }
  final Process process = await Process.start(
    runner,
    <String>[for (final String a in arguments) if (a != '--tui') a],
    mode: ProcessStartMode.inheritStdio,
  );
  exit(await process.exitCode);
}
''';
  }

  /// The imports for the runtime packages the project depends on.
  static String _runtimeImportSource(List<DVRuntimePackage> packages) => <String>[
        for (final DVRuntimePackage package in packages)
          if (package.clientImport != null)
            "import '${package.clientImport}' as ${package.name};\n",
      ].join();

  /// Installs each runtime package, handing it the `dartvel:` sections that
  /// configure runtimes. Nothing for a project with no runtime package.
  static String _runtimeInstallSource(
    List<DVRuntimePackage> packages, {
    required bool telegramConfigured,
  }) =>
      <String>[
        for (final DVRuntimePackage package in packages)
          if (package.clientImport != null && package.clientInstall != null)
            '  // ${package.name}: hosts, spatial backends and surfaces for runtimes this\n'
                '  // framework does not ship, plugged into its public extension points.\n'
                '  ${package.name}.${package.clientInstall}(<String, Object?>{'
                "${telegramConfigured ? "'telegram': cfg.DartvelConfig.telegram" : ''}"
                '});\n',
      ].join();

  /// `DVKioskPolicies.<name>`: every named policy under dartvel.kiosk.policies,
  /// as the kiosk section's own settings with the named entry's over them,
  /// parsed by the same parser dartvel doctor checks. There is no policy
  /// that is not in the declaration, so a kiosk window opened at runtime
  /// uses a declared one rather than an ad-hoc one.
  /// `dartvel.push`. A declaration the build cannot read is treated as none
  /// here: `dartvel build` reads it strictly and stops, and a generator that
  /// threw would hide that message behind its own.
  static DVPushConfig _pushConfig(YamlMap dv) {
    try {
      return DVPushConfig.parse(dv['push']);
    } on ArgumentError {
      return const DVPushConfig();
    }
  }

  static bool _hasDeviceKiosk(YamlMap dv) {
    final Object? kiosk = dv['kiosk'];
    return kiosk is Map && kiosk['enabled'] == true && (kiosk['scope'] ?? 'device') == 'device';
  }

  /// Installs the declared device-scope kiosk at start; nothing for a build
  /// that declares none or a display-scope one (those are windows).
  static String _deviceKioskInstallSource(YamlMap dv) {
    final Object? kiosk = dv['kiosk'];
    if (kiosk is! Map || kiosk['enabled'] != true || (kiosk['scope'] ?? 'device') != 'device') {
      return '';
    }
    return '''
  // The whole application under the declared kiosk policy.
  startDartvelKiosk();
}

/// Installs the declared device-scope kiosk policy: DV.Platform.display.kiosk
/// from then on. The exit PIN is a device-resolved secret, read through
/// DV.Secrets.
void startDartvelKiosk() {
  unawaited(DVPlatform.installKioskPolicy(
    DVKioskPolicies.device,
    readSecret: (String name) async => DV.Secrets.maybeGet(name),
  ));''';
  }

  /// `dartvel.scene3d.enabled`: Flutter Scene draws every `DVBox.scene`.
  /// The import and the call share one condition, so neither is emitted
  /// without the other.
  static bool _scene3dOn(YamlMap dv) => dvScene3dEnabledIn(dv);

  static String _scene3dImportSource(YamlMap dv) => _scene3dOn(dv)
      ? "import 'package:dartvel_scene/dartvel_scene.dart' show DVFlutterScene;\n"
      : '';

  static String _scene3dInstallSource(YamlMap dv) => _scene3dOn(dv)
      ? '  // dartvel.scene3d: every DVBox.scene renders through Flutter Scene\n'
          '  // rather than showing its poster.\n'
          '  DVFlutterScene.install();\n'
      : '';

  /// What the runtime file takes from config.g.dart: only what this build
  /// declares, so an unused import is not an analyzer finding in every app.
  static String _configImportSource(YamlMap dv) {
    final List<String> names = <String>[
      if (_hasDeviceKiosk(dv)) 'DVKioskPolicies',
      if (_hasDeviceProfileDisplays(dv)) 'DVDeviceProfiles',
    ];
    if (names.isEmpty) return '';
    return "import 'config.g.dart' show ${names.join(', ')};\n";
  }

  /// `dartvel.windowing.sharedState`, as the store the application uses.
  ///
  /// The specification documents four numbers here and the build read none
  /// of them. Two are constructor parameters already, with defaults equal to
  /// the documented values -- so a project that set spillThresholdKb: 64 got
  /// 32 and one that set debounceMs: 200 got 50. The setting was accepted,
  /// the build succeeded, and the number in the pubspec was decoration.
  ///
  /// Emitted only when the project tuned something. The store is built
  /// lazily with its own defaults, and replacing it with an identical one
  /// would be a line of generated code that exists to do what not writing it
  /// does.
  ///
  /// pollMs and sweepAfter are not here: there is no separate-process
  /// polling backend and no sweep of spilled files, so there is no parameter
  /// to pass them to. Named as absent rather than wired to nothing.
  /// Whether [_sharedStoreTuningSource] emits anything.
  ///
  /// Asks that function rather than repeating its conditions: the import
  /// list and the code it is for have to agree, and two copies of "did the
  /// project tune the store" is how a generated file comes to name a type it
  /// does not import.
  /// Whether [_windowingDeclarationSource] emits anything.
  ///
  /// Asks that function rather than repeating its conditions, for the same
  /// reason [_hasSharedStoreTuning] does: two copies of "did the project
  /// declare this" is how a generated file comes to name a type it does not
  /// import.
  static bool _hasWindowingDeclaration(YamlMap dv) =>
      _windowingDeclarationSource(dv).isNotEmpty;

  static bool _hasSharedStoreTuning(YamlMap dv) =>
      _sharedStoreTuningSource(dv).isNotEmpty;

  /// `dartvel.windowing.web` and `dartvel.windowing.android`.
  ///
  /// Three settings the specification documents and the build read none of,
  /// so a project that wrote `openInNewWindow: false` still reported the
  /// capability, still offered the control, and still opened a browser
  /// window when somebody pressed it.
  ///
  /// Emitted only where the project wrote one. A declaration of nothing is
  /// the platform's own answer, and a generated line setting every field to
  /// null would be code that exists to do what not writing it does.
  static String _windowingDeclarationSource(YamlMap dv) {
    final Object? windowing = dv['windowing'];
    if (windowing is! Map) return '';
    final Object? web = windowing['web'];
    final Object? android = windowing['android'];
    // `windowing.enabled: false` is the line DV-WINDOW-005 names. The
    // capability took the parameter from the first day and no build passed
    // one, so the setting withdrew nothing and open() blamed the target.
    final Object? enabled = windowing['enabled'];

    // Booleans only. `auto` on freeform is the documented default and means
    // the platform decides, which is what declaring nothing already does --
    // so it emits nothing rather than a third state nothing reads.
    final Object? inPage = web is Map ? web['inPageViews'] : null;
    final Object? newWindow = web is Map ? web['openInNewWindow'] : null;
    final Object? freeform = android is Map ? android['freeform'] : null;

    final List<String> arguments = <String>[
      if (enabled is bool) 'enabled: $enabled',
      if (inPage is bool) 'webInPageViews: $inPage',
      if (newWindow is bool) 'webOpenInNewWindow: $newWindow',
      if (freeform is bool) 'androidFreeform: $freeform',
    ];
    if (arguments.isEmpty) return '';

    return '  // dartvel.windowing.enabled, .web and .android. Narrows what\n'
        '  // the target offers; it cannot widen it, so a phone does not\n'
        '  // gain a second window by writing one down.\n'
        '  DVWindowManager.useWindowingDeclaration(\n'
        '    const DVWindowingDeclaration(${arguments.join(', ')}),\n'
        '  );\n';
  }

  static String _sharedStoreTuningSource(YamlMap dv) {
    final Object? windowing = dv['windowing'];
    final Object? shared =
        windowing is Map ? windowing['sharedState'] : null;
    if (shared is! Map) return '';

    final Object? debounce = shared['debounceMs'];
    final Object? threshold = shared['spillThresholdKb'];
    final List<String> arguments = <String>[
      // Numbers only. A value that is not one would reach generated source
      // as Duration(milliseconds: fast), which does not compile -- so a typo
      // in a pubspec would break the build with an error pointing at a
      // generated file nobody wrote.
      if (debounce is int) 'debounce: Duration(milliseconds: $debounce)',
      // Kilobytes in the pubspec, bytes in the constructor. The
      // specification writes Kb and the parameter is spillThresholdBytes;
      // passing the number through would spill at 64 bytes.
      if (threshold is int) 'spillThresholdBytes: ${threshold * 1024}',
    ];
    if (arguments.isEmpty) return '';

    return '  // dartvel.windowing.sharedState. Replaced rather than\n'
        '  // configured, because the store is what holds the values and\n'
        '  // useSharedStore is the hook that already existed.\n'
        '  //\n'
        '  // On the class, not through DV.Window: that getter answers with\n'
        '  // a DVWindowManager instance and this is a static.\n'
        '  DVWindowManager.useSharedStore(DVWindowSharedStore(\n'
        '    ${arguments.join(',\n    ')},\n'
        '  ));\n';
  }

  /// `dartvel.deviceProfiles.<id>.displays.<name>.index`, per profile that
  /// names any. The same reading as the CLI's windowing config, so what
  /// `dartvel inspect windows` lists is what the app resolves by.
  static Map<String, Map<String, int>> _deviceProfileDisplays(YamlMap dv) {
    final Object? profiles = dv['deviceProfiles'];
    if (profiles is! Map) return const <String, Map<String, int>>{};
    final Map<String, Map<String, int>> out = <String, Map<String, int>>{};
    profiles.forEach((Object? id, Object? body) {
      final Object? displays = body is Map ? body['displays'] : null;
      if (displays is! Map) return;
      final Map<String, int> names = <String, int>{};
      displays.forEach((Object? name, Object? entry) {
        final Object? index = entry is Map ? entry['index'] : null;
        if (index is int) names['$name'] = index;
      });
      if (names.isNotEmpty) out['$id'] = names;
    });
    return out;
  }

  static bool _hasDeviceProfileDisplays(YamlMap dv) => _deviceProfileDisplays(dv).isNotEmpty;

  /// `dartvel.deviceProfiles.<id>.kiosk`, per profile that declares one: the
  /// entry that goes over the kiosk section when that profile is built.
  static Map<String, Map<String, Object?>> _deviceProfileKiosks(YamlMap dv) {
    final Object? profiles = dv['deviceProfiles'];
    if (profiles is! Map) return const <String, Map<String, Object?>>{};
    final Map<String, Map<String, Object?>> out = <String, Map<String, Object?>>{};
    profiles.forEach((Object? id, Object? body) {
      final Object? kiosk = body is Map ? body['kiosk'] : null;
      if (kiosk is Map) out['$id'] = (_plain(kiosk) as Map).cast<String, Object?>();
    });
    return out;
  }

  /// Whether the config needs a DVDeviceProfiles at all: a profile that names
  /// a display or overrides the kiosk. Profiles that only describe hardware
  /// are the build's business, not the app's.
  static bool _hasDeviceProfiles(YamlMap dv) =>
      _hasDeviceProfileDisplays(dv) || _deviceProfileKiosks(dv).isNotEmpty;

  /// `DVDeviceProfiles`: the display names each profile declares, and the
  /// one the build selected. `--device-profile` becomes the
  /// DARTVEL_DEVICE_PROFILE define; nothing at run time can tell which
  /// machine it is on, so the build states it.
  static String _deviceProfilesSource(YamlMap dv) {
    if (!_hasDeviceProfiles(dv)) return '';
    final Map<String, Map<String, int>> profiles = _deviceProfileDisplays(dv);
    final StringBuffer out = StringBuffer()
      ..writeln()
      ..writeln('/// Device profiles, from dartvel.deviceProfiles in pubspec.yaml.')
      ..writeln('class DVDeviceProfiles {')
      ..writeln('  DVDeviceProfiles._();')
      ..writeln()
      ..writeln('  /// The profile this build was made for, from `dartvel build --device-profile`.')
      ..writeln("  static const String selected = String.fromEnvironment('DARTVEL_DEVICE_PROFILE', defaultValue: '');")
      ..writeln()
      ..writeln('  /// Display names by profile, each to the display index it names.')
      ..writeln('  static const Map<String, Map<String, int>> displays = <String, Map<String, int>>{');
    profiles.forEach((String id, Map<String, int> names) {
      final String body = names.entries.map((MapEntry<String, int> e) => "'${e.key}': ${e.value}").join(', ');
      out.writeln("    '$id': <String, int>{$body},");
    });
    out
      ..writeln('  };')
      ..writeln()
      ..writeln('  /// The selected profile\'s display names; empty when the build named')
      ..writeln('  /// no profile, so DVDisplayHint.byName then matches only OS names.')
      ..writeln('  static Map<String, int> get displayNames => displays[selected] ?? const <String, int>{};')
      ..writeln('}');
    return out.toString();
  }

  /// Installs the selected profile\'s display names before any window opens,
  /// so DVDisplayHint.byName resolves through the declaration.
  static String _deviceProfileInstallSource(YamlMap dv) {
    if (!_hasDeviceProfileDisplays(dv)) return '';
    return '  DVWindowManager.displayProfile = DVDeviceProfiles.displayNames;\n';
  }

  /// Whether any named policy is declared, so the config only imports the
  /// policy type when something in it is one.
  /// Whether the generated config names `DVKioskPolicy`, and so has to
  /// import it.
  ///
  /// Named policies are one of the two ways it gets there. The other is a
  /// device-scope declaration, which emits the `device` getter on its own --
  /// so gating the import on named policies alone produced a config.g.dart
  /// that named the type and did not import it, for the most ordinary kiosk
  /// declaration there is. It compiled nowhere, and the first anybody knew
  /// was Gradle two minutes into an Android build.
  static bool _hasKioskPolicies(YamlMap dv) {
    final Object? kiosk = dv['kiosk'];
    if (kiosk is! Map) return false;
    final Object? policies = kiosk['policies'];
    if (policies is Map && policies.isNotEmpty) return true;
    return kiosk['enabled'] == true &&
        (kiosk['scope'] ?? 'device') == 'device';
  }

  static String _kioskPoliciesSource(YamlMap dv) {
    final Object? kiosk = dv['kiosk'];
    final Map<String, Object?> section = kiosk is Map ? _plain(kiosk) as Map<String, Object?> : <String, Object?>{};
    final Object? declared = section['policies'];
    final Map<String, Object?> named = declared is Map ? declared.cast<String, Object?>() : <String, Object?>{};
    final Map<String, Object?> base = <String, Object?>{...section}
      ..remove('policies')
      ..remove('windows');
    final List<String> names = named.keys.where((String n) => RegExp(r'^[a-z][A-Za-z0-9]*$').hasMatch(n)).toList();
    final bool device = base['enabled'] == true && (base['scope'] ?? 'device') == 'device';
    final StringBuffer out = StringBuffer()
      ..writeln('/// Named kiosk policies, from dartvel.kiosk.policies in pubspec.yaml.')
      ..writeln('class DVKioskPolicies {')
      ..writeln('  DVKioskPolicies._();')
      ..writeln()
      ..writeln("  static const List<String> names = <String>[${names.map((String n) => "'$n'").join(', ')}];");
    if (device) {
      // The section itself is the device policy: what the whole application
      // runs under, installed at start. A profile's kiosk entry goes over it
      // when that profile is the one built -- chosen by the build's define,
      // because runtime never changes policy.
      final Map<String, Map<String, Object?>> overrides = _deviceProfileKiosks(dv);
      out.writeln();
      if (overrides.isEmpty) {
        out
          ..writeln('  /// The device-scope policy: the kiosk section itself.')
          ..writeln('  static DVKioskPolicy get device => DVKioskPolicy.parse(<String, Object?>{')
          ..writeln("    'kiosk': ${_dartLiteral(base, 2)},")
          ..writeln('  });');
      } else {
        out
          ..writeln('  /// The device-scope policy: the kiosk section, with the built')
          ..writeln("  /// profile's kiosk entry over it (dartvel build --device-profile).")
          ..writeln('  static DVKioskPolicy get device => switch (DVDeviceProfiles.selected) {');
        overrides.forEach((String id, Map<String, Object?> entry) {
          final Map<String, Object?> merged = <String, Object?>{...base, ...entry}
            ..remove('policies')
            ..remove('windows');
          out
            ..writeln("        '$id' => DVKioskPolicy.parse(<String, Object?>{")
            ..writeln("          'kiosk': ${_dartLiteral(merged, 5)},")
            ..writeln('        }),');
        });
        out
          ..writeln('        _ => DVKioskPolicy.parse(<String, Object?>{')
          ..writeln("          'kiosk': ${_dartLiteral(base, 5)},")
          ..writeln('        }),')
          ..writeln('      };');
      }
    }
    for (final String name in names) {
      final Object? entry = named[name];
      final Map<String, Object?> merged = <String, Object?>{
        ...base,
        if (entry is Map) ...entry.cast<String, Object?>(),
      };
      out
        ..writeln()
        ..writeln('  static DVKioskPolicy get $name => DVKioskPolicy.parse(<String, Object?>{')
        ..writeln("    'kiosk': ${_dartLiteral(merged, 2)},")
        ..writeln('  });');
    }
    out.writeln('}');
    return out.toString();
  }

  /// Whether the project declares anything DV.Memory reads: a `memory`
  /// section, or a device profile with its own `memory` override.
  /// True when the pubspec turns Studio on: `dartvel.admin.enabled: true`.
  static bool _studioOn(YamlMap dv) {
    final Object? admin = dv['admin'];
    return admin is Map && admin['enabled'] == true;
  }

  static bool _hasMemoryConfig(YamlMap dv) {
    if (dv['memory'] != null) return true;
    final Object? profiles = dv['deviceProfiles'];
    return profiles is Map &&
        profiles.values.any((Object? body) => body is Map && body['memory'] != null);
  }

  /// Installs dartvel.memory, and each device profile's memory override, as
  /// the configuration DV.Memory.allocate applies.
  ///
  /// Handed over as the declaration itself and parsed by DVMemoryConfig at
  /// startup, so the runtime reads the same rules doctor checked rather than
  /// a second reading of them. The device profile the build selected comes
  /// from DARTVEL_DEVICE_PROFILE, which DV.Memory reads itself.
  static String _memoryConfigSource(YamlMap dv) {
    if (!_hasMemoryConfig(dv)) return '';
    final Map<String, Object?> section = <String, Object?>{
      if (dv['memory'] != null) 'memory': _plain(dv['memory']),
    };
    final Object? profiles = dv['deviceProfiles'];
    if (profiles is Map) {
      final Map<String, Object?> kept = <String, Object?>{};
      profiles.forEach((Object? id, Object? body) {
        if (body is! Map) return;
        final Map<String, Object?> fields = <String, Object?>{
          for (final String key in const <String>['platform', 'ram', 'memory'])
            if (body[key] != null) key: _plain(body[key]),
        };
        if (fields.isNotEmpty) kept['$id'] = fields;
      });
      if (kept.isNotEmpty) section['deviceProfiles'] = kept;
    }
    return '  // dartvel.memory: the defaults and ceilings every DV.Memory.allocate\n'
        '  // applies.\n'
        '  DVMemory.configure(DVMemoryConfig.parse(${_dartLiteral(section, 1)}));\n';
  }

  /// YAML nodes as plain Dart values.
  static Object? _plain(Object? value) {
    if (value is Map) {
      return <String, Object?>{for (final MapEntry<Object?, Object?> e in value.entries) '${e.key}': _plain(e.value)};
    }
    if (value is List) return <Object?>[for (final Object? v in value) _plain(v)];
    return value;
  }

  /// A Dart map/list/scalar literal for [value], indented for reading.
  static String _dartLiteral(Object? value, int depth) {
    final String pad = '  ' * (depth + 1);
    final String close = '  ' * depth;
    if (value is Map) {
      if (value.isEmpty) return '<String, Object?>{}';
      final StringBuffer b = StringBuffer('<String, Object?>{\n');
      for (final MapEntry<Object?, Object?> e in value.entries) {
        b.writeln("$pad'${esc('${e.key}')}': ${_dartLiteral(e.value, depth + 1)},");
      }
      return '$b$close}';
    }
    if (value is List) {
      if (value.isEmpty) return '<Object?>[]';
      return '<Object?>[${value.map((Object? v) => _dartLiteral(v, depth + 1)).join(', ')}]';
    }
    if (value is String) return "'${esc(value)}'";
    if (value == null || value is num || value is bool) return '$value';
    return "'${esc('$value')}'";
  }

  static void _generateSsgBuilder(
    List<_PageEntry> entries,
    List<String> imports,
    String root,
  ) {
    final sb = StringBuffer();
    sb.writeln('// GENERATED – do not edit.');
    sb.writeln('import \'dart:convert\';');
    sb.writeln('import \'dart:io\';');
    sb.writeln('import \'package:dartvel_flutter/dartvel_flutter.dart\';');

    sb.writeln(imports.join('\n'));

    sb.writeln('void main() async {');
    sb.writeln("  final outDir = Directory('build/web/_ssg');");
    sb.writeln(
      '  if (!outDir.existsSync()) outDir.createSync(recursive: true);',
    );
    sb.writeln("  stdout.writeln('Generating SSG data...');");

    for (final e in entries) {
      final i = e.importIndex;
      final className = e.publicName;
      final routePath = e.route;
      final prefix = 'p$i';
      final isDynamic = routePath.contains(':');

      sb.writeln('  // $routePath');
      if (e.isFunctional) {
        sb.writeln('  // Skipped functional widget page: $routePath');
        continue;
      }
      sb.writeln('  try {');
      sb.writeln('    final page = const $prefix.$className();');

      if (isDynamic) {
        sb.writeln('    final paths = await page.staticPaths;');
        sb.writeln('    for (final params in paths) {');
        sb.writeln('      final data = await page.loadData(params, {});');
        sb.writeln('      if (data != null) {');
        sb.writeln('        String key = "$routePath";');
        sb.writeln(
          '        params.forEach((k, v) => key = key.replaceAll(":\$k", v));',
        );
        sb.writeln('        final bytes = utf8.encode(key);');
        sb.writeln('        final filename = base64Url.encode(bytes);');
        sb.writeln(
          '        File("\${outDir.path}/\$filename.json").writeAsStringSync(jsonEncode(data));',
        );
        sb.writeln('      }');
        sb.writeln('    }');
      } else {
        sb.writeln('    final data = await page.loadData({}, {});');
        sb.writeln('    if (data != null) {');
        sb.writeln('      final key = "$routePath";');
        sb.writeln('      final bytes = utf8.encode(key);');
        sb.writeln('      final filename = base64Url.encode(bytes);');
        sb.writeln(
          '      File("\${outDir.path}/\$filename.json").writeAsStringSync(jsonEncode(data));',
        );
        sb.writeln('    }');
      }
      sb.writeln('  } catch (e) {');
      // Keep SSG page errors non-fatal; page-specific diagnostics can be added here.
      sb.writeln('  }');
    }
    sb.writeln("  stdout.writeln('SSG generation complete.');");
    sb.writeln('}');

    final ssgFile = File(p.join(root, '.dartvel', 'ssg_builder.dart'));
    if (!ssgFile.parent.existsSync()) {
      ssgFile.parent.createSync(recursive: true);
    }
    ssgFile.writeAsStringSync(sb.toString());
  }


  /// The `dartvel.semantics` setting, which is either a bool or a map.
  ///
  /// Both spellings are accepted because both are the obvious thing to write:
  /// `semantics: false` and `semantics: {enabled: false}`.
  static Object? _dartvelSemantics(String root) {
    final file = File(p.join(root, 'pubspec.yaml'));
    if (!file.existsSync()) return null;
    try {
      final doc = loadYaml(file.readAsStringSync());
      final dartvel = doc is YamlMap ? doc['dartvel'] : null;
      return dartvel is YamlMap ? dartvel['semantics'] : null;
    } on Object {
      return null;
    }
  }

  /// The module's own backend, asked for before the application's.
  ///
  /// Only for a project that is itself a module. Compiled into a parent, this
  /// code runs inside an application whose base URL is the parent's -- and a
  /// split-backend or federated module's functions are not there. The parent
  /// puts the address in the registry when it mounts it; standing alone,
  /// nothing has registered this module and the application's own base is
  /// the right answer.
  static String _moduleBackendSource(Object? dv) {
    final Object? section = dv is Map ? dv['module'] : null;
    if (section is! Map) return '';
    final Object? id = section['id'];
    if (id == null || '$id'.trim().isEmpty) return '';
    return '    // This project is the `$id` module. Mounted with a backend\n'
        '    // of its own, its functions answer there rather than on\n'
        '    // whatever application this code was compiled into.\n'
        "    final mounted = DV.Modules.maybeGet('$id')?.apiBase;\n"
        '    if (mounted != null && mounted.isNotEmpty) return mounted;\n';
  }

  /// `modules.g.dart`: the mounted modules as the registry sees them, and a
  /// typed accessor for each.
  ///
  /// An extension rather than static members: DV.Modules is a registry the
  /// framework owns, and generated code cannot add statics to it -- but an
  /// extension getter reads exactly as the specification writes it,
  /// `DV.Modules.store`.
  /// The registration alone, importing core and nothing else.
  ///
  /// Split from the typed accessors because the backend has to run this. The
  /// registry decides where a schema-isolated module's tables are and which
  /// database its models use, and a backend process that never registered
  /// anything saw every module as unmounted -- so its models resolved the
  /// plain table name in the application's database, which nothing had
  /// created. Backend functions are where model queries actually run.
  ///
  /// The backend is a pure Dart server with no dart:ui, so this file cannot
  /// import dartvel_flutter. DV.Modules is core's registry, so it does not
  /// need to.
  static String _moduleRegistrationSource({
    required List<DVModuleMount> modules,
  }) {
    final StringBuffer out = StringBuffer()
      ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
      ..writeln('library dartvel_client_modules_data;')
      ..writeln()
      // Only when there is something to register: an application
      // that mounts no modules would otherwise generate a file whose
      // single import is unused, and the generated project is
      // required to analyze clean.
      ..write(modules.isEmpty
          ? ''
          : "import 'package:dartvel_core/dartvel.dart';\n");
    // A module that declares a start function is told it has been
    // registered, here, because this is the one file both the client runtime
    // and the server run. Its main library is imported under a prefix and
    // only for that function: a module names its types after its own domain.
    // The same import carries the module's lifecycle hooks, which are
    // top-level functions in the same library.
    final List<DVModuleMount> started = <DVModuleMount>[
      for (final DVModuleMount m in modules)
        if (m.mounted && (m.start != null || m.hooks.isNotEmpty)) m,
    ];
    for (int i = 0; i < started.length; i++) {
      final List<String> shown = <String>{
        if (started[i].start != null) started[i].start!,
        ...started[i].hooks.values,
      }.toList();
      out.writeln("import 'package:${started[i].packageName}/"
          "${started[i].packageName}.dart' as dvModuleStart$i "
          'show ${shown.join(', ')};');
    }
    out
      ..writeln()
      ..writeln('/// Registers every module this application mounts.')
      ..writeln('///')
      ..writeln('/// Called by the generated runtime and by the generated')
      ..writeln('/// server, so DV.Modules.<id> is the module the build')
      ..writeln('/// mounted in both processes rather than an unknown id.')
      ..writeln('void registerDartvelModules() {');
    if (modules.isNotEmpty) {
      // Which module owns each page, for the router and the server to send
      // a switched-off module's pages to not found.
      out.writeln('  dvModuleRegistry.routeOwners = dartvelModuleRouteOwners;');
    }
    for (final DVModuleMount m in modules) {
      final int importIndex = started.indexOf(m);
      final int startIndex = m.start == null ? -1 : importIndex;
      out
        ..writeln(startIndex < 0
            ? '  dvModuleRegistry.register('
            : '  dvModuleStart$startIndex.${m.start}(dvModuleRegistry.register(')
        ..writeln("    id: '${m.id}',")
        ..writeln("    mountPath: '${m.mount}',")
        ..writeln('    config: const <String, Object?>{')
        ..writeln("      'deployment': '${m.deployment.name}',")
        ..writeln("      'sitemap': ${m.inSitemap},")
        ..writeln("      'package': '${m.packageName}',")
        ..writeln("      'routes': ${m.routes.length},")
        // The four modes, so a module can ask what it was mounted as rather
        // than assume. A module that inherits the parent's theme and one
        // that owns its own are different applications on screen, and the
        // difference is decided by the parent's declaration.
        ..writeln("      'shell': '${m.shell}',")
        ..writeln("      'auth': '${m.auth}',")
        ..writeln("      'theme': '${m.theme}',")
        ..writeln("      'data': '${m.data}',");
      // What crosses the module boundary, both directions. Read by the
      // runtime accessor: a global the module does not export is not the
      // parent's to read, and one the parent does not hand down is not
      // there to be found.
      if (m.exportedGlobals.isNotEmpty || m.inheritedGlobals.isNotEmpty) {
        String quoted(List<String> names) =>
            names.map((String n) => "'$n'").join(', ');
        out.writeln("      'globals': <String, Object?>{");
        if (m.exportedGlobals.isNotEmpty) {
          out.writeln("        'export': <String>[${quoted(m.exportedGlobals)}],");
        }
        if (m.inheritedGlobals.isNotEmpty) {
          out.writeln("        'inherit': <String>[${quoted(m.inheritedGlobals)}],");
        }
        out.writeln('      },');
      }
      if (m.location != null) out.writeln("      'location': '${m.location}',");
      // Where the module's own functions answer. Its generated client reads
      // this before falling back to the application's base, which is what
      // makes split-backend more than a word in a pubspec.
      if (m.backend != null) out.writeln("      'backend': '${m.backend}',");
      if (m.name != null) out.writeln("      'name': '${m.name}',");
      if (m.version != null) out.writeln("      'version': '${m.version}',");
      // What the module says about its own life: what it needs, whether the
      // application can do without it, what it does, and its settings. The
      // registry reads these when it switches modules on and off.
      if (m.description != null) {
        out.writeln("      'description': ${_dartLiteral(m.description, 3)},");
      }
      if (m.dependsOn.isNotEmpty) {
        out.writeln("      'dependsOn': <String>[${m.dependsOn.map((String d) => "'$d'").join(', ')}],");
      }
      if (m.isRequired) out.writeln("      'required': true,");
      if (!m.enabledByDefault) out.writeln("      'enabled': false,");
      if (m.settings.isNotEmpty) {
        out.writeln("      'settings': ${_dartLiteral(m.settings, 3)},");
      }
      // What the application told the module where it mounted it.
      if (m.config.isNotEmpty) {
        out.writeln("      'config': ${_dartLiteral(m.config, 3)},");
      }
      out.writeln('    },');
      if (m.assets.isNotEmpty) {
        // The module's own paths to the ones that find the files here, so
        // module code asks by its own name and the mount point stays out
        // of it.
        out.writeln('    assets: const <String, String>{');
        m.assets.forEach((String own, String mounted) {
          out.writeln("      '$own': '$mounted',");
        });
        out.writeln('    },');
      }
      if (m.hooks.isNotEmpty) {
        out.writeln('    hooks: DVModuleHooks(');
        for (final MapEntry<String, String> hook in m.hooks.entries) {
          out.writeln('      ${hook.key}: dvModuleStart$importIndex.${hook.value},');
        }
        out.writeln('    ),');
      }
      // The data the module's data models own, emptied when it is
      // uninstalled. Cascaded so a start function still receives the module.
      final String owned = <String>[
        for (final DVModuleOwnedTable t in m.ownedTables)
          "..ownsData('${t.model}', () => dvPurgeModuleTable('${m.id}', '${t.table}', column: '${t.column}'))",
      ].join('\n    ');
      out.writeln(startIndex < 0
          ? '  )${owned.isEmpty ? '' : '\n    $owned'};'
          : '  )${owned.isEmpty ? '' : '\n    $owned'});');
    }
    out.writeln('}');
    // Which module answers each mounted page, so the router and the server
    // can send a switched-off module's pages to not found. Two modules can
    // share a mount point; only the route knows its owner.
    out
      ..writeln()
      ..writeln('/// The module that owns each mounted page, by route.');
    final List<String> owners = <String>[
      for (final DVModuleMount m in modules)
        if (m.mounted && m.compiledIntoParent)
          for (final DVModuleRoute r in m.routes) "  '${r.mounted}': '${m.id}',",
    ];
    if (owners.isEmpty) {
      out.writeln('const Map<String, String> dartvelModuleRouteOwners = <String, String>{};');
    } else {
      out
        ..writeln('const Map<String, String> dartvelModuleRouteOwners = <String, String>{')
        ..writeln(owners.join('\n'))
        ..writeln('};');
    }
    return out.toString();
  }

  /// The typed accessors, which are Flutter: a route target is DVRouteTarget.
  static String _modulesSource({
    required List<DVModuleMount> modules,
  }) {
    // A module generated from a described API is reached as its calls
    // rather than as a registry entry: it has no pages, no models and no
    // backend, so DVModule is the one thing about it an application does
    // not want. The specification writes DV.Modules.vendorErp.getOrder(...)
    // and this is what makes that resolve.
    final List<DVModuleMount> describedApis = modules
        .where((DVModuleMount m) =>
            m.kind == 'describedApi' || m.surface != null)
        .toList();
    final StringBuffer out = StringBuffer()
      ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
      ..writeln('library dartvel_client_modules;')
      ..writeln()
      ..writeln("import 'package:dartvel_flutter/dartvel_flutter.dart';");
    for (final DVModuleMount m in describedApis) {
      out.writeln("import 'package:${m.packageName}/${m.packageName}.dart';");
    }
    // Each module's client-only contributions: its lib/ui.dart may import
    // Flutter, so it is reached from here and never from the registration
    // the server runs.
    final List<DVModuleMount> withUi = <DVModuleMount>[
      for (final DVModuleMount m in modules)
        if (m.mounted && m.ui != null) m,
    ];
    for (int i = 0; i < withUi.length; i++) {
      out.writeln("import 'package:${withUi[i].packageName}/ui.dart' as dvModuleUi$i show ${withUi[i].ui};");
    }    if (withUi.isNotEmpty) {
      out.writeln("import 'package:dartvel_core/dartvel.dart' show dvModuleRegistry;");
    }
    out
      ..writeln()
      // Re-exported so everything that used to import this file for the
      // registration still finds it, the generated runtime included.
      ..writeln("export 'modules_data.g.dart' show registerDartvelModules;")
      ..writeln()
      ..writeln("/// Runs each module's client-only contributions (dartvel.module.ui),")
      ..writeln('/// once the modules are registered.')
      ..writeln('void startDartvelModuleUi() {')
      ..writeln(<String>[
        for (int i = 0; i < withUi.length; i++)
          "  dvModuleUi$i.${withUi[i].ui}(dvModuleRegistry('${withUi[i].id}'));",
      ].join('\n'))
      ..writeln('}')
      // The module's own types are not re-exported. This file reaches the
      // barrel every page imports, and a module generated from somebody's
      // document names its types after their domain: an Order, a Status, a
      // Customer. One of those colliding with a model would be an ambiguous
      // import in every page, and not one the application could fix. A page
      // that wants to name the type imports the module's package, which it
      // depends on already.
      ..writeln();
    if (modules.isEmpty) {
      out
        ..writeln('/// This application mounts no modules.')
        ..writeln('extension DartvelModules on DVModuleRegistry {}');
      return out.toString();
    }
    // Typed targets per module, named for the route inside the module
    // rather than for the mount: the same module mounted elsewhere is the
    // same page, and a name carrying the mount point would change with it.
    for (final DVModuleMount m in modules) {
      if (m.routes.isEmpty) continue;
      final String className = '${_moduleClass(m.id)}ModuleRoutes';
      out
        ..writeln('/// Typed routes for the `${m.id}` module, as this')
        ..writeln('/// application mounts it.')
        ..writeln('class $className {')
        ..writeln('  const $className();')
        ..writeln();
      // Named as the application's own DVRoutes are: a detail page under its
      // list (`/products` and `/products/:id`) takes its parameter on the end
      // (`productsId`) instead of stopping the build.
      final Map<String, String> targetNames = _pageTargetNames(
          m.routes.map((DVModuleRoute route) => _withinModule(route.mounted, m.mount)));
      final Set<String> written = <String>{};
      for (final DVModuleRoute route in m.routes) {
        final String within = _withinModule(route.mounted, m.mount);
        final String clean = within.replaceAll(RegExp(r'/:[A-Za-z0-9_]+'), '');
        final String name = targetNames[within]!;
        if (!written.add(name)) continue;
        final List<String> params = RegExp(r':([A-Za-z0-9_]+)')
            .allMatches(route.mounted)
            .map((RegExpMatch match) => match.group(1)!)
            .toList();
        // As for DVRoutes: the pre-camel-case name, deprecated, for one
        // release.
        final String legacy =
            name == _routeTargetName(clean) ? _legacyRouteTargetName(clean) : name;
        if (params.isEmpty) {
          out.writeln("  DVRouteTarget get $name => const DVRouteTarget('${route.mounted}');");
          if (legacy != name) {
            out
              ..writeln("  @Deprecated('Use $className.$name.')")
              ..writeln('  // ignore: non_constant_identifier_names')
              ..writeln('  DVRouteTarget get $legacy => $name;');
          }
        } else {
          final String signature = params.map((String p) => 'required String $p').join(', ');
          var interpolated = route.mounted;
          for (final String p in params) {
            interpolated = interpolated.replaceFirst(':$p', '\$$p');
          }
          out.writeln("  DVRouteTarget $name({$signature}) => DVRouteTarget('$interpolated');");
          if (legacy != name) {
            final String forwarded = params.map((String p) => '$p: $p').join(', ');
            out
              ..writeln("  @Deprecated('Use $className.$name.')")
              ..writeln('  // ignore: non_constant_identifier_names')
              ..writeln('  DVRouteTarget $legacy({$signature}) => $name($forwarded);');
          }
        }
      }
      out
        ..writeln('}')
        ..writeln();
    }

    out
      ..writeln('/// The modules this application mounts, by name.')
      ..writeln('extension DartvelModules on DVModuleRegistry {');
    for (final DVModuleMount m in modules) {
      final String getter = _moduleGetter(m.id);
      final String? surface = m.surface;
      if (surface != null && m.kind != 'describedApi') {
        out
          ..writeln('  /// The `${m.id}` module, generated from a foreign source.')
          ..writeln('  ///')
          ..writeln('  /// What each operation does on a device, in a browser and on')
          ..writeln("  /// the backend is declared in the module's own pubspec, and")
          ..writeln('  /// the environment is chosen when the application is compiled.')
          ..writeln('  $surface get $getter => const $surface();')
          ..writeln();
        continue;
      }
      if (m.kind == 'describedApi') {
        final String api = '${dvClassName(m.id)}Api';
        out
          ..writeln('  /// The `${m.id}` API, generated from the document it')
          ..writeln('  /// was added from and called over DV.Http.')
          ..writeln('  ///')
          ..writeln('  /// Its host is declared in the module\'s own pubspec')
          ..writeln('  /// and installed by configureDartvelHttp, so a base')
          ..writeln('  /// URL, a credential, a retry policy and a timeout')
          ..writeln('  /// are configuration rather than code.')
          ..writeln('  $api get $getter => const $api();')
          ..writeln();
        continue;
      }
      out
        ..writeln('  /// The `${m.id}` module, mounted at `${m.mount}`.')
        ..writeln("  DVModule get $getter => this('${m.id}');")
        ..writeln();
      if (m.routes.isNotEmpty) {
        out
          ..writeln('  /// The `${m.id}` module\'s pages, as typed targets.')
          ..writeln("  ${_moduleClass(m.id)}ModuleRoutes get ${getter}Routes =>")
          ..writeln('      const ${_moduleClass(m.id)}ModuleRoutes();')
          ..writeln();
      }
    }
    out.writeln('}');
    return out.toString();
  }

  /// [mounted] with the mount point taken off: the route inside the module.
  static String _withinModule(String mounted, String mount) {
    if (mount == '/' || !mounted.startsWith(mount)) return mounted;
    final String within = mounted.substring(mount.length);
    return within.isEmpty ? '/' : within;
  }

  /// A class name for a module id.
  static String _moduleClass(String id) {
    final String getter = _moduleGetter(id);
    return getter.isEmpty ? 'Module' : getter[0].toUpperCase() + getter.substring(1);
  }

  /// A Dart identifier for a module id.
  static String _moduleGetter(String id) => dvModuleGetterName(id);

  /// A short alias for a mounted module's import, so two modules cannot
  /// collide in the parent's router.
  static String _moduleAlias(String id) =>
      'm_${id.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_')}';

  /// One definition, shared with the module mounts: a parent naming a
  /// mounted module's generated page has to arrive at the same class name.
  static String _generatedPageWidgetName(String functionName) =>
      dvGeneratedPageWidgetName(functionName);


  /// The policy `@DVPage(policy: ...)` declares, or null.
  ///
  /// Read by the same shape `_pageScaffoldSpec` reads its arguments with,
  /// because the annotation is one annotation and two parsers for it drift.
  /// This one was missing entirely: the argument was declared, documented in
  /// the specification as the usage example, and read by nothing, so a page
  /// carrying the annotation for guarding it was open to everybody.
  static String? _pagePolicy(String source) => dvPagePolicyFromSource(source);

  /// The middleware keys `@DVUseMiddleware([...])` declares on this page.
  ///
  /// The same parser the backend generator uses on the same annotation, for
  /// the reason the policy parser is shared: one annotation read by two
  /// parsers is two answers waiting to disagree.
  static List<String> _pageMiddleware(
    String source, {
    DVMiddlewareConfig config = DVMiddlewareConfig.empty,
  }) => dvMiddlewareKeysFromSource(source, config: config);

  /// The `DVPageSitemap(...)` a page declares, as written, or null.
  ///
  /// Re-emitted rather than rebuilt from parsed parts, so an argument the
  /// annotation carried and this parser does not know about survives into
  /// the router instead of being dropped on the way through. The result is
  /// checked by the analyzer, because the router is compiled.
  /// The sentence `@DVPage(description:)` declares, as a Dart string
  /// literal, or null.
  ///
  /// Re-emitted as written so an escape or an adjacent-string concatenation
  /// survives; [_namedStringArg] is the same reader the title goes through.
  static String? _pageDescription(String source) {
    final String? args = dvAnnotationArgs(source, 'DVPage');
    if (args == null) return null;
    return _namedStringArg(args, 'description');
  }

  /// `@DVPage(image:)`, the picture a link to the page unfurls as, as a Dart
  /// string literal, or null.
  static String? _pageSeoImage(String source) {
    final String? args = dvAnnotationArgs(source, 'DVPage');
    if (args == null) return null;
    return _namedStringArg(args, 'image');
  }

  /// `@DVPage(card: DVSeoCard(...))` as the expression the page's SEO carries.
  ///
  /// Re-emitted as written, like `sitemap:`. A `builder:` names a function in
  /// the page's own file, which the router imports deferred: it becomes a
  /// closure calling that function through the page's import, so nothing in
  /// the deferred library is touched until the card is drawn, after the page
  /// has loaded -- and the expression is then not const.
  static ({String source, bool isConst})? _pageCard(String source,
      {required String alias, required Set<String> symbols}) {
    final String? args = dvAnnotationArgs(source, 'DVPage');
    if (args == null) return null;
    for (final String arg in dvSplitArgs(args)) {
      if (!RegExp(r'^card\s*:').hasMatch(arg)) continue;
      String value = arg.substring(arg.indexOf(':') + 1).trim();
      if (value.isEmpty || value == 'null') return null;
      value = value.replaceFirst(RegExp(r'^const\s+'), '');
      final RegExp builder = RegExp(r'builder\s*:\s*([A-Za-z_][\w.]*)');
      final RegExpMatch? named = builder.firstMatch(value);
      if (named == null) return (source: value, isConst: true);
      final String function = named.group(1)!;
      final String head = function.split('.').first;
      final String target =
          symbols.contains(head) ? '$alias.$function' : function;
      value = value.replaceRange(named.start, named.end,
          'builder: (BuildContext context, DVSeoCardContent card) => '
          '$target(context, card)');
      return (source: value, isConst: false);
    }
    return null;
  }

  /// The SeoProps a page declares through `@DVPage(description:, image:,
  /// card:)`, or null when it declares none of them. The description comes
  /// first: the static build reads it back out of the router by that shape.
  static String? _pageSeoPropsSource(_PageEntry e) {
    final List<String> fields = <String>[
      if (e.description != null) 'description: ${e.description}',
      if (e.seoImage != null) 'imageUrl: ${e.seoImage}',
      if (e.card != null) 'card: ${e.card!.source}',
    ];
    if (fields.isEmpty) return null;
    final bool isConst = e.card?.isConst ?? true;
    return '${isConst ? 'const ' : ''}SeoProps(${fields.join(', ')})';
  }

  static String? _pageSitemap(String source) {
    final String? args = dvAnnotationArgs(source, 'DVPage');
    if (args == null) return null;
    for (final String arg in dvSplitArgs(args)) {
      if (!RegExp(r'^sitemap\s*:').hasMatch(arg)) continue;
      final String value = arg.substring(arg.indexOf(':') + 1).trim();
      if (value.isEmpty || value == 'null') return null;
      // `const` is added where it is emitted, so a page that wrote the
      // keyword and one that left it out produce the same constant.
      return value.replaceFirst(RegExp(r'^const\s+'), '');
    }
    return null;
  }

  static String _pageScaffoldSpec(String source) {
    final String? args = dvAnnotationArgs(source, 'DVPage');
    if (args == null) {
      return _sourceBuildsScaffold(source)
          ? 'const DVPageScaffoldSpec(scaffold: false)'
          : 'const DVPageScaffoldSpec()';
    }

    return _scaffoldSpecFromArgs(
      args,
      buildsScaffold: _sourceBuildsScaffold(source),
    );
  }

  /// A `DVPageScaffoldSpec` literal from the arguments of an annotation that
  /// carries the shell properties.
  ///
  /// Split out of [_pageScaffoldSpec] for `@DVHomeWidget`, which the
  /// specification says supports the same shell properties as `DVPage`.
  /// "The same" has to mean one parser: two of them agree on `title` and
  /// then disagree about whether `scaffold: false` was written, and the
  /// result is a page that looks slightly wrong on one route.
  static String _scaffoldSpecFromArgs(
    String args, {
    required bool buildsScaffold,
  }) {
    final fields = <String>[];

    final title = _namedStringArg(args, 'title');
    if (title != null) fields.add('title: $title');

    final shell = _namedEnumArg(args, 'shell', 'DVPageShellMode');
    if (shell != null) fields.add('shell: $shell');

    for (final name in [
      'scaffold',
      'showAppBar',
      'safeArea',
      'centerTitle',
      'extendBody',
      'resizeToAvoidBottomInset',
      'selectable',
      'findable',
      'scroll',
    ]) {
      final value = _namedBoolArg(args, name);
      if (value != null) fields.add('$name: $value');
    }
    if (buildsScaffold && _namedBoolArg(args, 'scaffold') == null) {
      fields.add('scaffold: false');
    }

    for (final name in ['backgroundColor', 'appBarBackgroundColor']) {
      final value = _namedIntArg(args, name);
      if (value != null) fields.add('$name: $value');
    }

    // The page's own interaction analytics, re-emitted as written (inside the
    // spec's const) so `DVPageAnalytics.off` and `DVPageAnalytics(clicks:
    // false)` both survive.
    for (final String arg in dvSplitArgs(args)) {
      if (!RegExp(r'^analytics\s*:').hasMatch(arg)) continue;
      final String value = arg.substring(arg.indexOf(':') + 1).trim()
          .replaceFirst(RegExp(r'^const\s+'), '');
      if (value.isNotEmpty && value != 'null') fields.add('analytics: $value');
    }

    if (fields.isEmpty) return 'const DVPageScaffoldSpec()';
    return 'const DVPageScaffoldSpec(${fields.join(', ')})';
  }

  static bool _sourceBuildsScaffold(String source) {
    return RegExp(
      r'\b(?:Scaffold|CupertinoPageScaffold)\s*\(',
    ).hasMatch(source);
  }

  /// One Dart string literal, with its quotes and any `r` prefix.
  ///
  /// `\'` is matched as one unit. A pattern that treats it as a closing
  /// quote ends the literal early, and the text re-emitted from it is
  /// `'Dartvel is Flutter\'`, which does not compile and takes every page in
  /// the project down with it.
  static const String _oneLiteral =
      r"""(?:r?'(?:[^'\\]|\\.)*'|r?"(?:[^"\\]|\\.)*")""";

  /// A run of adjacent string literals, which Dart joins into one string.
  ///
  /// A sentence worth writing does not fit on one line, so it is written as
  /// `'first half ' 'second half'`. Reading only the first literal returns a
  /// sentence cut off at its first line, and that is the dangerous shape:
  /// half a description still reads as a finished one, so nothing looks
  /// wrong in the page, in the router or in the meta tag it ends up in.
  static const String _literalRun = '$_oneLiteral(?:\\s*$_oneLiteral)*';

  static String? _namedStringArg(String args, String name) {
    final match = RegExp(
      '$name\\s*:\\s*($_literalRun)',
      dotAll: true,
    ).firstMatch(args);
    return match?.group(1);
  }

  static String? _namedEnumArg(String args, String name, String enumName) {
    final match = RegExp(
      '$name\\s*:\\s*($enumName\\.[A-Za-z_][A-Za-z0-9_]*)',
    ).firstMatch(args);
    return match?.group(1);
  }

  static String? _namedBoolArg(String args, String name) {
    final match = RegExp('$name\\s*:\\s*(true|false)').firstMatch(args);
    return match?.group(1);
  }

  static String? _namedIntArg(String args, String name) {
    final match = RegExp(
      '$name\\s*:\\s*(0x[0-9A-Fa-f]+|[0-9]+)',
    ).firstMatch(args);
    return match?.group(1);
  }


  /// Every `@DVHomeWidget()` in the project, by generated class name.
  ///
  /// The annotation sits above the widget it marks, on its own line or
  /// beside `@DVFunctionalWidget()`, and the input is private like every
  /// other generation input -- so the name the page builds is the public one
  /// the generator made.
  /// Every `@DVHomeWidget()` in the project at [root].
  ///
  /// Public because the Android build needs the same list to write a
  /// provider per widget, and two scans that could disagree about what a
  /// home widget is would be a widget on the home screen opening a route
  /// the router does not have.
  static List<DVHomeWidgetSpec> homeWidgetsIn(String root) =>
      _homeWidgetEntriesIn(root)
          .map((_HomeWidgetEntry e) => e.spec)
          .toList(growable: false);

  /// [pkgName] is only needed to write the import a widget class's route
  /// requires, so callers that want the specs alone -- the Android and Apple
  /// packaging, the build check -- may leave it out.
  static List<_HomeWidgetEntry> _homeWidgetEntriesIn(String root,
      [String pkgName = '']) {
    final Directory libDir = Directory(p.join(root, 'lib'));
    if (!libDir.existsSync()) return const <_HomeWidgetEntry>[];
    // The pattern is core's, shared with the build check that decides
    // whether this target has anywhere to put a widget. Two copies is how
    // the build came to report one set of widgets and package another.
    final RegExp declaration = dvHomeWidgetDeclaration;
    final List<File> files = libDir
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .where((File file) => file.path.endsWith('.dart'))
        .where((File file) => !file.path
            .contains('${p.separator}dartvel_client${p.separator}'))
        .toList()
      ..sort((File a, File b) => a.path.compareTo(b.path));

    final List<_HomeWidgetEntry> found = <_HomeWidgetEntry>[];
    final Set<String> claimed = <String>{};
    for (final File file in files) {
      final String source = file.readAsStringSync();
      if (!dvSourceDeclaresHomeWidget(source)) continue;
      final String rel =
          p.relative(file.path, from: root).replaceAll('\\', '/');
      for (final RegExpMatch match in declaration.allMatches(source)) {
        final String args = dvHomeWidgetAnnotationArgs(match);
        final String declared = dvHomeWidgetDeclaredName(match);
        // The specification puts the annotation on any widget, and the two
        // shapes are generated in opposite directions.
        //
        // A function is lowered into a widget class this generator writes,
        // so the input is private and the public name is Dartvel's -- a
        // public input would leave two names for one widget with the
        // application free to use the wrong one.
        //
        // A class is already a widget. There is nothing to generate from it,
        // so the route reaches the developer's own class where it lives, and
        // a private class cannot be named from the generated router at all.
        // That is the same rule, for the same reason, as a `@DVPage` class
        // input.
        final bool isClass = dvHomeWidgetIsClass(match);
        if (isClass && declared.startsWith('_')) {
          throw StateError(
            'Home widget class $declared in $rel is private, so the '
            'generated route at /widgets/... cannot name it. Make it public: '
            'a widget class is generated from nothing, it is used where it '
            'is, which is why this one rule runs the other way from a '
            'private @DVHomeWidget function.',
          );
        }
        if (!isClass && !declared.startsWith('_')) {
          throw StateError(
            'Dartvel generation inputs must be private. Rename $declared to '
            '_$declared in $rel: the home widget Dartvel generates is the '
            'public name, and application code refers to that.',
          );
        }
        final String name = isClass ? declared : _publicWidgetName(declared);
        final String id = dvHomeWidgetId(name);
        if (!claimed.add(id)) {
          // Two widgets under one identifier is a home screen that shows one
          // of them and a launch that reaches whichever the router listed
          // last -- both silent.
          throw StateError(
            'Two home widgets generate the identifier "$id". Rename one of '
            'them: a home widget is found again by its identifier, on a '
            'screen somebody has already put it on.',
          );
        }
        found.add(_HomeWidgetEntry(
          spec: DVHomeWidgetSpec(
            id: id,
            name: name,
            route: dvHomeWidgetRoute(id),
            title: _unquoted(_namedStringArg(args, 'title')),
          ),
          // The same parser a page's shell properties go through, on the
          // same argument names. A second parser would agree on the common
          // case and drift on the rest, and the drift shows up as a page
          // that looks slightly wrong rather than as anything reported.
          //
          // Including the rule about a widget that builds its own Scaffold:
          // wrapping that in another is two backgrounds and two app bars,
          // which renders and is wrong. The look is at the file, as it is
          // for a page -- a file holding one widget with a Scaffold and one
          // without gives them both the widget's own, which is the safe
          // direction of the two.
          scaffold: _scaffoldSpecFromArgs(
            args,
            buildsScaffold: _sourceBuildsScaffold(source),
          ),
          // Where the class lives, for the import the router needs. Null for
          // a function, whose generated class the router already has through
          // widgets.g.dart.
          importPath: isClass
              ? rel.replaceFirst(RegExp('^lib/'), 'package:$pkgName/')
              : null,
          // The page's own heading, unless a bar carries the title or the
          // widget brings a Scaffold of its own.
          // The literal as written, 'true' or 'false', not a bool.
          heading: _namedBoolArg(args, 'showAppBar') == 'true' ||
                  _namedBoolArg(args, 'scaffold') == 'false' ||
                  _sourceBuildsScaffold(source)
              ? null
              : _unquoted(_namedStringArg(args, 'title')),
        ));
      }
    }
    return found;
  }

  /// The text of a Dart string literal the generator parsed back out.
  ///
  /// `_namedStringArg` returns the literal with its quotes, because its other
  /// caller writes it straight back into generated source. A title also has
  /// to travel to a launcher's widget picker and to WidgetKit's gallery,
  /// where it is not Dart, so it is unwrapped once here rather than at each
  /// place that shows it -- a quote shown to a person is the kind of thing
  /// that survives review because it looks deliberate.
  static String? _unquoted(String? literal) {
    if (literal == null) return null;
    final List<RegExpMatch> fragments =
        RegExp(_oneLiteral).allMatches(literal.trim()).toList();
    if (fragments.isEmpty) return null;
    final StringBuffer joined = StringBuffer();
    for (final RegExpMatch fragment in fragments) {
      String value = fragment[0]!;
      final bool raw = value.startsWith('r');
      if (raw) value = value.substring(1);
      if (value.length < 2) return null;
      final String body = value.substring(1, value.length - 1);
      // A raw literal has no escapes to undo; in any other one `\'` stands
      // for an apostrophe, and a launcher's widget picker showing a
      // backslash is the kind of thing that survives review because it
      // looks deliberate.
      joined.write(raw ? body : _unescapeLiteral(body));
    }
    return joined.toString();
  }

  /// The escapes in a Dart string literal's body, as the text they stand for.
  static String _unescapeLiteral(String body) => body.replaceAllMapped(
        RegExp(r'\\(.)'),
        (Match m) => switch (m.group(1)!) {
          'n' => '\n',
          't' => '\t',
          'r' => '\r',
          final String other => other,
        },
      );

  /// `_stepCounterWidget` as `StepCounterWidget`.
  static String _publicWidgetName(String declared) {
    final String bare = declared.startsWith('_') ? declared.substring(1) : declared;
    return bare.isEmpty ? bare : bare[0].toUpperCase() + bare.substring(1);
  }

  /// `home_widgets.g.dart`: what the application declares, for the packaging
  /// that puts them on a home screen and for anything resolving a launch.
  ///
  /// Written even when there are none, because the barrel exports it
  /// unconditionally and a conditional export is a second thing to get wrong.
  static String _homeWidgetsSource(
    List<DVHomeWidgetSpec> widgets,
  ) {
    final StringBuffer out = StringBuffer()
      ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
      ..writeln('library dartvel_client_home_widgets;')
      ..writeln()
      ..writeln("import 'package:dartvel_core/dartvel.dart';")
      ..writeln()
      ..writeln('/// The home-screen widgets this application declares.')
      ..writeln(
          'const List<DVHomeWidgetSpec> dartvelHomeWidgets = <DVHomeWidgetSpec>[');
    for (final DVHomeWidgetSpec widget in widgets) {
      out
        ..writeln('  DVHomeWidgetSpec(')
        ..writeln("    id: '${esc(widget.id)}',")
        ..writeln("    name: '${esc(widget.name)}',")
        ..writeln("    route: '${esc(widget.route)}',");
      // Only when there is one. A title written out as the identifier would
      // make "this widget has no name of its own" unanswerable from the
      // generated list, which is where the packaging reads it from.
      final String? title = widget.title;
      if (title != null && title.isNotEmpty) {
        out.writeln("    title: '${esc(title)}',");
      }
      out.writeln('  ),');
    }
    out.writeln('];');
    return out.toString();
  }

  static void _generateFunctionalWidgets({
    required String root,
    required String pkgName,
    required String hideModels,
    required File outputFile,
  }) {
    final libDir = Directory(p.join(root, 'lib'));
    final entries = <_FunctionalWidgetEntry>[];
    final Set<String> sourceImports = <String>{};
    if (libDir.existsSync()) {
      final files = libDir
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .where(
            (file) => !file.path.contains(
              '${p.separator}dartvel_client${p.separator}',
            ),
          )
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      for (final file in files) {
        final source = file.readAsStringSync();
        if (!source.contains('@DVFunctionalWidget(')) continue;
        final rel = p.relative(file.path, from: root).replaceAll('\\', '/');
        final importPath = rel.replaceFirst(
          RegExp(r'^lib/'),
          'package:$pkgName/',
        );
        final List<_FunctionalWidgetEntry> found =
            _functionalWidgetsInSource(source, importPath, rel);
        entries.addAll(found);
        // A widget's body is lowered here just as a page's is, so it needs the
        // same imports. Without them a component built out of the
        // application's own widgets resolved to nothing, and the compiler
        // reported it as "Not a constant expression" on a string literal --
        // true, and nowhere near the cause.
        if (found.any((_FunctionalWidgetEntry e) => e.body != null)) {
          sourceImports.addAll(_importsFor(source, rel, pkgName));
        }
      }
    }

    _validateFunctionalWidgetNames(entries);

    // A set, because the three the generated library always needs are very
    // often among the source imports carried over too. A repeat compiles only
    // because duplicate_import is a lint rather than an error, so it breaks
    // any project that promotes its lints -- which a framework's own output
    // should survive. Insertion-ordered, so the file reads the same each run
    // and does not churn in diffs.
    final imports = <String>{
      "import 'dart:async';",
      "import 'package:material_ui/material_ui.dart'$hideModels;",
      // DV hidden: the copied source imports bring it, the barrel's or core's,
      // exactly as the source file resolved it. Both at once is ambiguous.
      "import 'package:dartvel_flutter/dartvel_flutter.dart'${_hideWith(hideModels, 'DV')};",
      ...sourceImports,
    };
    final importAliases = <String, String>{};
    for (final entry in entries) {
      importAliases.putIfAbsent(
        entry.importPath,
        () => 'w${importAliases.length}',
      );
    }
    for (final item in importAliases.entries) {
      imports.add("import '${item.key}' as ${item.value};");
    }
    for (int i = 0; i < entries.length; i++) {
      entries[i] = entries[i].copyWith(
        alias: importAliases[entries[i].importPath]!,
      );
    }

    final buffer = StringBuffer()
      ..writeln('// GENERATED – do not edit.')
      ..writeln(
        '// ignore_for_file: non_constant_identifier_names, unused_import${hideModels.isEmpty ? '' : ', $dvUndefinedHiddenName'}',
      )
      ..writeln('library dartvel_client_widgets;')
      ..writeln()
      ..writeln(imports.join('\n'))
      ..writeln();

    for (final entry in entries) {
      buffer.writeln(_functionalWidgetClass(entry));
    }

    outputFile.writeAsStringSync(buffer.toString());
  }


  /// Writes `application.g.dart`: the application root and the `DV` the
  /// barrel exports, whose `run` boots the process.
  ///
  /// `@DVBoot` functions run in path order, then declaration order. An
  /// `@DVAppRoot` replaces the default `MaterialApp.router` for an existing
  /// Flutter application that keeps its own root; a pure Dartvel application
  /// declares none.
  static void _generateApplicationEntry({required String root, required String pkgName, required String title, required Map<Object?, Object?> dv}) {
    final imports = <String>{
      "import 'dart:async';",
      "import 'dart:convert';",
      "import 'package:material_ui/material_ui.dart';",
      "import 'package:dartvel_flutter/dartvel_flutter.dart' hide DV;",
      "import 'package:dartvel_flutter/dartvel_flutter.dart' as runtime;",
      "import 'router.g.dart';",
      "import 'dartvel_runtime.dart' show negotiateDartvelLaunch;",
      "import 'package:dartvel_core/dartvel.dart' as core;",
    };
    final hooks = <String>[];
    String? appRoot;
    var declarationIndex = 0;
    final files = Directory(p.join(root, 'lib')).listSync(recursive: true, followLinks: false)
        .whereType<File>().where((f) => f.path.endsWith('.dart') && !f.path.contains('${p.separator}dartvel_client${p.separator}'))
        .toList()..sort((a,b)=>a.path.compareTo(b.path));
    for (final file in files) {
      final source = file.readAsStringSync();
      final rel = p.relative(file.path, from: root).replaceAll('\\', '/');
      final masked = dvDartSourceView(source).masked;
      for (final annotation in RegExp(r'@(DVAppRoot)\s*\(').allMatches(masked)) {
        final kind = annotation.group(1)!;
        final annotationClose = _matchingParen(source, annotation.end - 1);
        if (annotationClose < 0) throw StateError('Unclosed @$kind in $rel');
        final declaration = RegExp(r'^\s*(?:@[\w.]+(?:\([^()]*\))?\s*)*(?:Future<void>|void|Widget)\s+(_[A-Za-z]\w*)\s*\(').firstMatch(source.substring(annotationClose + 1));
        if (declaration == null) throw StateError('@$kind requires a private function in $rel');
        final open = annotationClose + 1 + declaration.end - 1;
        final close = _matchingParen(source, open);
        final body = dvFunctionBodyAfter(source, close);
        if (body == null) throw StateError('@$kind requires a function body in $rel');
        // Every import of its file, the client barrel included: the body is
        // copied, and the names it uses -- a generated function, a model --
        // resolve through the same imports here as they did there.
        imports.addAll(_importsFor(source, rel, pkgName));
        final params = dvSplitArgs(source.substring(open + 1, close));
        final expression = body.expression;
        final alias = 'entry${declarationIndex++}';
        imports.add("import 'package:$pkgName/${rel.substring(4)}' as $alias;");
        final rawBody = body.isBlock ? body.statements! : (kind == 'DVBoot' ? '$expression;' : 'return $expression;');
        _refusePrivateReferences(body: rawBody, source: source, rel: rel, pageName: declaration.group(1)!);
        final rendered = _qualifySourceSymbols(rawBody, alias, _topLevelSourceSymbols(source));
        {
          if (appRoot != null) throw StateError('Only one @DVAppRoot is allowed. Duplicate in $rel');
          if (params.length != 2 || !params[0].startsWith('BuildContext ') || !params[1].startsWith('DVAppParts ')) throw StateError('@DVAppRoot takes BuildContext and DVAppParts in $rel');
          final context = params[0].split(' ').last;
          final parts = params[1].split(' ').last;
          if (!rendered.contains('$parts.router')) throw StateError('DV-RUN-006: @DVAppRoot must use $parts.router ($rel).');
          appRoot = '(BuildContext $context) { final $parts = DVAppParts(router: router); $rendered }';
        }
      }
    }
    // The app entry runs the boot functions whose entries include it; one
    // that names only other entries is not even imported here.
    for (final DVBootHook hook in bootHooks(root: root, pkgName: pkgName, aliasPrefix: 'boot')) {
      if (!hook.runsIn('app')) continue;
      imports.addAll(hook.imports);
      hooks.add(hook.step);
    }
    imports.add("import 'package:dartvel_core/framework.dart' as framework;");
    // An inlined root may name the project's own @DVFunctionalWidget classes,
    // which exist only in widgets.g.dart (written on every generation, after
    // this entry).
    if (appRoot != null) {
      imports.add("import 'widgets.g.dart';");
    }
    // dartvel.accessibility.defaultControls: installed before the first frame and
    // the root inside the frame, above the MaterialApp, so an app's own
    // highContrastTheme is chosen as Flutter chooses it. A misspelt setting
    // stops the build rather than being read as off.
    final DVAccessibilityDefaultControlsConfig accessibilityDefaultControls;
    try {
      accessibilityDefaultControls = DVAccessibilityDefaultControlsConfig.fromSection(dv);
    } on ArgumentError catch (error) {
      throw StateError('${error.name}: ${error.message}');
    }
    // dartvel.theme: the project's own colours, so everything the framework
    // draws for it (pages, link preview cards, menus, Studio) is in them.
    final String lightTheme = _rootThemeSource(dv, 'light');
    final String darkTheme = _rootThemeSource(dv, 'dark');
    final String defaultRoot = "MaterialApp.router(title: '${esc(title)}', theme: $lightTheme, darkTheme: $darkTheme"
        "${accessibilityDefaultControls.enabled ? ', highContrastTheme: dvHighContrastTheme($lightTheme), highContrastDarkTheme: dvHighContrastTheme($darkTheme)' : ''}"
        ', themeMode: .system, routerConfig: router)';
    final String rootWidget = appRoot == null ? defaultRoot : 'Builder(builder: $appRoot)';
    final out = StringBuffer('// GENERATED – do not edit.\n// ignore_for_file: non_constant_identifier_names, unused_import\n')
      ..writeln(imports.join('\n'))
      ..writeln('Widget createDartvelApp({List<String> args = const []}) {')
      ..writeln('  final router = createDartvelRouter(arguments: args);')
      ..write(dv['timers'] == true ? "  DVTimers.install(app: '${esc(pkgName)}');\n" : '')
      ..writeln(accessibilityDefaultControls.enabled
          ? "  ${accessibilityDefaultControls.installSource(app: pkgName)}\n"
              '  return DVAccessibilityFrame(child: $rootWidget);'
          : '  return $rootWidget;')
      ..writeln('}')
      // Outside the DV class: a boot body naming the application's own
      // Session, Auth or Cache would otherwise resolve to DV's static.
      ..writeln('final List<framework.DVBootStep> _dvBootSteps = <framework.DVBootStep>[${hooks.join(',')}];')
      // The splash a device shows, with its loading bar, while the boot steps
      // run: the launch screen's colours and picture, the picture carried here
      // because a device build has nothing that serves dartvel-splash.png.
      ..writeln('final runtime.DVStudioSplash? _dvBootSplash = ${_bootSplashSource(dv, root)};')
      // The door dartvel build --brownfield starts the project through: the same
      // root and boot steps as DV.run, entered as embedded and with no launch,
      // because the host application owns the process. Hidden from the barrel.
      ..writeln('Future<void> dartvelRunEmbedded(String project) => dvRunApplication(const <String>[], root: () => createDartvelApp(), boot: _dvBootSteps, entry: core.DVEntry.embedded(project));')
      ..writeln('abstract final class DV {')
      ..writeln('  static Future<void> run([List<String>? args]) => dvRunApplication(args ?? dvLaunchArguments, root: () => createDartvelApp(args: args ?? dvLaunchArguments), boot: _dvBootSteps, launch: negotiateDartvelLaunch, splash: _dvBootSplash);');
    // Static members are not inherited in Dart, so the runtime's namespace is
    // forwarded member by member -- each with its declared type, or
    // `DV.Auth.signIn(...)` would be a dynamic call that compiles with any
    // arguments. A test reads the runtime's class and fails on a member
    // missing here.
    out
      ..write(_dvFacadeForwarders)
      ..writeln('}');
    File(p.join(root, 'lib/dartvel_client/application.g.dart')).writeAsStringSync(out.toString());
  }

  /// Every `@DVBoot` function in lib/, in path order then declaration
  /// order, lowered into a `framework.DVBootStep` the app entry and the
  /// server entry both run. A function in a file that imports Flutter (or the
  /// client barrel, which does) can only run in the app; asking for it on a
  /// server entry is refused with DV-RUN-008, since the server is pure Dart.
  static List<DVBootHook> bootHooks({required String root, required String pkgName, required String aliasPrefix}) {
    final List<DVBootHook> hooks = <DVBootHook>[];
    var index = 0;
    final files = Directory(p.join(root, 'lib')).listSync(recursive: true, followLinks: false)
        .whereType<File>().where((f) => f.path.endsWith('.dart') && !f.path.contains('${p.separator}dartvel_client${p.separator}'))
        .toList()..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      final source = file.readAsStringSync();
      final rel = p.relative(file.path, from: root).replaceAll('\\', '/');
      final masked = dvDartSourceView(source).masked;
      for (final annotation in RegExp(r'@DVBoot\s*\(').allMatches(masked)) {
        final annotationClose = _matchingParen(source, annotation.end - 1);
        if (annotationClose < 0) throw StateError('Unclosed @DVBoot in $rel');
        final declaration = RegExp(r'^\s*(?:@[\w.]+(?:\([^()]*\))?\s*)*(?:Future<void>|void)\s+(_[A-Za-z]\w*)\s*\(').firstMatch(source.substring(annotationClose + 1));
        if (declaration == null) throw StateError('@DVBoot requires a private function in $rel');
        final open = annotationClose + 1 + declaration.end - 1;
        final close = _matchingParen(source, open);
        final body = dvFunctionBodyAfter(source, close);
        if (body == null) throw StateError('@DVBoot requires a function body in $rel');
        final params = dvSplitArgs(source.substring(open + 1, close));
        if (params.length != 1 || !params.first.startsWith('DVBoot ')) throw StateError('@DVBoot takes one DVBoot context in $rel');
        final name = params.first.split(' ').last;
        // Every import of its file, the client barrel included. The body is
        // copied into application.g.dart, and with the barrel dropped a boot
        // function calling one of the application's generated functions
        // (`ownedProTools()`) analysed clean in its own file and failed the
        // web build with "Undefined name". A server entry never sees these:
        // a file importing the barrel is UI-bound, and refused there.
        final sourceImports = _importsFor(source, rel, pkgName).toSet();
        // The SDK libraries the body uses (dart:io in a server boot, say),
        // which _importsFor leaves to callers that already import them.
        sourceImports.addAll(RegExp(r"^\s*import\s+'(dart:[\w:]+)'\s*;", multiLine: true).allMatches(source).map((RegExpMatch m) => "import '${m.group(1)}';"));
        final uiBound = RegExp(r"""^\s*import\s+['"](?:package:flutter/|package:dartvel_flutter/|[^'"]*dartvel_client/dartvel_client\.dart)""", multiLine: true).hasMatch(source);
        final alias = '$aliasPrefix${index++}';
        final rawBody = body.isBlock ? body.statements! : '${body.expression};';
        _refusePrivateReferences(body: rawBody, source: source, rel: rel, pageName: declaration.group(1)!);
        final rendered = _qualifySourceSymbols(rawBody, alias, _topLevelSourceSymbols(source));
        final args = dvAnnotationArgs(source.substring(annotation.start), 'DVBoot') ?? '';
        final entriesArg = dvSplitArgs(args).where((a) => a.startsWith('entries:')).toList();
        final entries = entriesArg.isEmpty ? const <String>{} : RegExp(r'(?:DVEntryKind)?\.(\w+)').allMatches(entriesArg.first.substring(8)).map((m) => m.group(1)!).toSet();
        final entriesCode = entries.isEmpty ? '' : 'entries: <core.DVEntryKind>{${entries.map((e) => 'core.DVEntryKind.$e').join(', ')}}, ';
        hooks.add(DVBootHook(
          rel: rel,
          imports: <String>{...sourceImports, "import 'package:$pkgName/${rel.substring(4)}' as $alias;"},
          step: 'framework.DVBootStep(${entriesCode}run: (core.DVBoot $name) async { $rendered })',
          entries: entries,
          uiBound: uiBound,
        ));
      }
    }
    return hooks;
  }

  /// The runtime `DV`'s public statics, forwarded with their types.
  static const String _dvFacadeForwarders = r'''
  static DVTopProgress get progress => runtime.DV.progress;
  static T global<T>([T? instance, String namespace = '']) => runtime.DV.global<T>(instance, namespace);
  static DVLifecycleRegistry get lifecycle => runtime.DV.lifecycle;
  static DVModuleRegistry get Modules => runtime.DV.Modules;
  static Future<T> transaction<T>(FutureOr<T> Function(DVContext context) body, {bool isolated = false}) => runtime.DV.transaction<T>(body, isolated: isolated);
  static DVPlatform get Platform => runtime.DV.Platform;
  static DVNavigation get Navigation => runtime.DV.Navigation;
  static DVLocation get Location => runtime.DV.Location;
  static DVBluetooth get Bluetooth => runtime.DV.Bluetooth;
  static DVNfc get NFC => runtime.DV.NFC;
  static DVClipboard get Clipboard => runtime.DV.Clipboard;
  static DVShare get Share => runtime.DV.Share;
  static DVSensors get Sensors => runtime.DV.Sensors;
  static DVBiometrics get Biometrics => runtime.DV.Biometrics;
  static DVDeepLinks get DeepLinking => runtime.DV.DeepLinking;
  static DVHaptics get Haptics => runtime.DV.Haptics;
  static DVContacts get Contacts => runtime.DV.Contacts;
  static DVAuth get Auth => runtime.DV.Auth;
  static DVSessionSignal get Session => runtime.DV.Session;
  static core.DVAnalyticsRuntime get Analytics => runtime.DV.Analytics;
  static core.DVPrivacy get Privacy => runtime.DV.Privacy;
  static DVAds get Ads => runtime.DV.Ads;
  static DVTheme get Theme => runtime.DV.Theme;
  static DVAI get AI => runtime.DV.AI;
  static DVBilling get Billing => runtime.DV.Billing;
  static DVCalls get Calls => runtime.DV.Calls;
  static DVPurchases get Purchases => runtime.DV.Purchases;
  static DVDatabase get DB => runtime.DV.DB;
  static DVDatabase get Database => runtime.DV.Database;
  static DVCache get Cache => runtime.DV.Cache;
  @Deprecated('Use DV.FileStorage. DV.Storage is removed in the next minor.')
  static DVStorage get Storage => runtime.DV.FileStorage;
  static DVStorage get FileStorage => runtime.DV.FileStorage;
  static DVStorage get BlobStorage => runtime.DV.BlobStorage;
  static DVQueues get Queues => runtime.DV.Queues;
  static DVQueues get Jobs => runtime.DV.Jobs;
  static DVWorkers get Workers => runtime.DV.Workers;
  static DVNotificationsService get Notifications => runtime.DV.Notifications;
  static DVNotificationsService get notifications => runtime.DV.notifications;
  static DVUpdates get Updates => runtime.DV.Updates;
  static DVSecrets get Secrets => runtime.DV.Secrets;
  static DVMemory get Memory => runtime.DV.Memory;
  static core.DVHttp get Http => runtime.DV.Http;
  static core.DVWebhooks get Webhooks => runtime.DV.Webhooks;
  static core.DVValidation get Validation => runtime.DV.Validation;
  static core.DVEvents get Events => runtime.DV.Events;
  static DVTestHarness get Test => runtime.DV.Test;
  static core.DVCSRF get CSRF => runtime.DV.CSRF;
  static core.DVCSRF get Csrf => runtime.DV.Csrf;
  static DVI18n get I18n => runtime.DV.I18n;
  static DVAccessibility get Accessibility => runtime.DV.Accessibility;
  static DVTimers get Timers => runtime.DV.Timers;
  static DVObservabilityAndLogging get ObservabilityAndLogging => runtime.DV.ObservabilityAndLogging;
  static DVTenants get Tenants => runtime.DV.Tenants;
  static DVCrashes get Crashes => runtime.DV.Crashes;
  static String get currentTenant => runtime.DV.currentTenant;
  static set currentTenant(String tenant) => runtime.DV.currentTenant = tenant;
  static R withTenant<R>(String tenant, R Function() callback) => runtime.DV.withTenant<R>(tenant, callback);
  static void registerRuntime({required String Function() baseUrl, required String Function() apiBasePath, required Uri Function(String path) api}) => runtime.DV.registerRuntime(baseUrl: baseUrl, apiBasePath: apiBasePath, api: api);
  static String get baseUrl => runtime.DV.baseUrl;
  static String get apiBasePath => runtime.DV.apiBasePath;
  static Uri api(String path) => runtime.DV.api(path);
  static Future<DVShellResult> $(String command, {Map<String, String> environment = const <String, String>{}, String? workingDirectory}) => runtime.DV.$(command, environment: environment, workingDirectory: workingDirectory);
  static const DVLog log = runtime.DV.log;
''';

  /// Renders one `@DVFunctionalWidget` as a widget class.
  ///
  /// A widget rather than a function, which is what this used to emit. A
  /// function has no element: it cannot be const, cannot hold state, cannot be
  /// rebuilt independently of its parent, and cannot reach a BuildContext
  /// unless every caller threads one in. "Dartvel decides whether a widget is
  /// stateless" is not something a function can ever do.
  ///
  /// Call sites are unchanged -- `FeatureCard('a', 'b')` reads the same
  /// against a constructor as against a function -- so this is strictly more
  /// capable at the same syntax.
  static String _functionalWidgetClass(_FunctionalWidgetEntry entry) {
    final List<_WidgetParameter> parameters =
        _widgetParameters(entry.parameters);
    // A widget already has a context; asking the caller for one would be the
    // threading a function forced.
    // The widget's own file is imported only through its prefix, so a type
    // (or a default) declared there is reached through it, inside generics
    // and function types too. Written bare, `DVSignal<TicketDraft>` analysed
    // clean in its file and failed the web build: "Type 'TicketDraft' not
    // found".
    String own(String code) =>
        _qualifySourceSymbols(code, entry.alias, entry.sourceSymbols);
    final List<_WidgetParameter> fields = <_WidgetParameter>[
      for (final _WidgetParameter p in parameters)
        if (!p.isBuildContext)
          _WidgetParameter(
            type: own(p.type),
            name: p.name,
            isNamed: p.isNamed,
            isRequired: p.isRequired,
            defaultValue: p.defaultValue == null ? null : own(p.defaultValue!),
          ),
    ];

    // Declaring parameters of a primary constructor: each one is the field.
    final List<String> positional = <String>[
      for (final _WidgetParameter p in fields)
        if (!p.isNamed) 'final ${p.type} ${p.name}',
    ];
    final List<String> named = <String>[
      for (final _WidgetParameter p in fields)
        if (p.isNamed)
          '${p.isRequired && p.defaultValue == null ? 'required ' : ''}'
              'final ${p.type} ${p.name}'
              '${p.defaultValue == null ? '' : ' = ${p.defaultValue}'}',
      'super.key',
    ];

    final DVFunctionBody? body = entry.body;
    final String rendered;
    if (body == null) {
      rendered =
          '    return ${entry.alias}.${entry.sourceName}(${entry.argumentList});';
    } else if (body.isBlock) {
      rendered = _qualifySourceSymbols(
        body.statements!,
        entry.alias,
        entry.sourceSymbols,
      );
    } else {
      rendered = _indentGeneratedReturn(
        _qualifySourceSymbols(body.expression!, entry.alias, entry.sourceSymbols),
      );
    }

    final StringBuffer out = StringBuffer()
      ..writeln(
        'class const ${entry.generatedName}('
        '${positional.join(', ')}${positional.isEmpty ? '' : ', '}'
        '{${named.join(', ')}}) extends StatelessWidget {',
      )
      // pageScrollToTop: the frame goes round what the function builds, which
      // keeps its own returns in a method of its own.
      ..write(entry.pageScrollToTop
          ? '  @override\n'
              '  Widget build(BuildContext context) => DVPageScrollFrame(child: _build(context));\n\n'
              '  Widget _build(BuildContext context) {\n'
          : '  @override\n  Widget build(BuildContext context) {\n')
      ..write(_promotableLocals(fields, body == null ? null : rendered))
      ..writeln(rendered)
      ..writeln('  }')
      ..writeln('}');
    return out.toString();
  }

  /// Locals for the nullable parameters [body] reads, so a null check on one
  /// promotes as it did in the source function.
  ///
  /// The generated class holds each parameter as a field, and Dart does not
  /// promote a field after a null check: `href == null ? a : f(href)` compiled
  /// in the function and failed in the widget. A parameter the body never
  /// mentions gets no local, which would be an unused variable, and one the
  /// body assigns is left assignable, as a parameter is.
  static String _promotableLocals(List<_WidgetParameter> fields, String? body) {
    if (body == null) return '';
    final StringBuffer out = StringBuffer();
    for (final _WidgetParameter p in fields) {
      if (!p.type.endsWith('?')) continue;
      final String name = RegExp.escape(p.name);
      if (!RegExp('(?<![\\w\$.])$name(?![\\w\$])').hasMatch(body)) continue;
      final bool assigned =
          RegExp('(?<![\\w\$.])$name\\s*(\\?\\?=|=(?!=))').hasMatch(body);
      out.writeln('    ${assigned ? '' : 'final '}${p.type} ${p.name} = this.${p.name};');
    }
    return out.toString();
  }

  /// Splits a parameter list into the pieces a class needs.
  static List<_WidgetParameter> _widgetParameters(String parameters) {
    final String trimmed = parameters.trim();
    if (trimmed.isEmpty) return const <_WidgetParameter>[];

    final List<_WidgetParameter> out = <_WidgetParameter>[];
    bool named = false;
    final List<String> parts = _splitTopLevel(trimmed);
    for (int index = 0; index < parts.length; index++) {
      String part = parts[index].trim();
      if (part.startsWith('{')) {
        named = true;
        part = part.substring(1).trim();
      }
      // Only the last parameter closes the named group: an earlier one ending
      // in `}` is a default such as `const <String, int>{}`.
      if (named && index == parts.length - 1 && part.endsWith('}')) part = part.substring(0, part.length - 1).trim();
      if (part.isEmpty) continue;

      String? defaultValue;
      final int equals = part.indexOf('=');
      if (equals != -1) {
        defaultValue = part.substring(equals + 1).trim();
        part = part.substring(0, equals).trim();
      }
      final bool required = part.startsWith('required ');
      if (required) part = part.substring('required '.length).trim();

      final int space = part.lastIndexOf(' ');
      if (space == -1) continue;
      out.add(_WidgetParameter(
        type: part.substring(0, space).trim(),
        name: part.substring(space + 1).trim(),
        isNamed: named,
        isRequired: required,
        defaultValue: defaultValue,
      ));
    }
    return out;
  }

  static List<_FunctionalWidgetEntry> _functionalWidgetsInSource(
    String source,
    String importPath,
    String sourcePath,
  ) {
    final entries = <_FunctionalWidgetEntry>[];
    int cursor = 0;
    while (true) {
      final annotation = source.indexOf('@DVFunctionalWidget(', cursor);
      if (annotation == -1) break;
      // The annotation's attributes: `pageScrollToTop: true` adds the long-page
      // "To the bottom / Back to top" button around what it builds.
      final int attributesEnd = _matchingParen(source, annotation + '@DVFunctionalWidget'.length);
      final bool pageScrollToTop = attributesEnd != -1 &&
          RegExp(r'\bpageScrollToTop\s*:\s*true\b').hasMatch(source.substring(annotation, attributesEnd));
      final widgetToken = source.indexOf('Widget', annotation);
      if (widgetToken == -1) break;
      final annotationStart = annotation < 240 ? 0 : annotation - 240;
      final annotationBlock = source.substring(annotationStart, widgetToken);
      if (annotationBlock.contains('@DVPage')) {
        cursor = widgetToken + 'Widget'.length;
        continue;
      }
      final nameMatch = RegExp(
        r'Widget\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(',
      ).firstMatch(source.substring(widgetToken));
      if (nameMatch == null) {
        cursor = widgetToken + 'Widget'.length;
        continue;
      }
      final sourceName = nameMatch.group(1)!;
      if (!sourceName.startsWith('_')) {
        throw StateError(
          'Dartvel functional widget generation inputs must be private. Rename '
          '$sourceName to _$sourceName and use the generated '
          '${_generatedWidgetName('_$sourceName')} widget from '
          'dartvel_client/dartvel_client.dart. File: $sourcePath',
        );
      }
      final openParen = widgetToken + nameMatch.end - 1;
      final closeParen = _matchingParen(source, openParen);
      if (closeParen == -1) {
        cursor = openParen + 1;
        continue;
      }
      final parameters = source.substring(openParen + 1, closeParen).trim();
      final DVFunctionBody? body = dvFunctionBodyAfter(source, closeParen);
      if (body == null) {
        throw StateError(
          'Dartvel private functional widget input $sourceName in $sourcePath '
          'has no body. A functional widget is a function returning a widget, '
          'either Widget $sourceName(...) => DVText(...) or with a block.',
        );
      }
      // The same rule as a page: a lowered widget body cannot see a private
      // top-level symbol from the file it came from, and emitting the
      // reference anyway produces generated code that does not compile.
      _refusePrivateReferences(
        body: body.isBlock ? body.statements! : body.expression!,
        source: source,
        rel: sourcePath,
        pageName: sourceName,
      );

      final String? expressionBody = body.expression;
      entries.add(
        _FunctionalWidgetEntry(
          importPath: importPath,
          sourcePath: sourcePath,
          alias: '',
          sourceName: sourceName,
          generatedName: _generatedWidgetName(sourceName),
          parameters: parameters,
          argumentList: _argumentList(parameters),
          expressionBody: expressionBody,
          body: body,
          sourceSymbols: _topLevelSourceSymbols(source),
          pageScrollToTop: pageScrollToTop,
        ),
      );
      cursor = closeParen + 1;
    }
    return entries;
  }


  /// Refuses a lowered body that reaches for a private top-level symbol.
  ///
  /// The body is moved into the generated router, where a private symbol from
  /// the page's own file is not visible. Emitting the reference anyway
  /// produced generated code that did not compile, and the error named a line
  /// in a file the developer never wrote.
  ///
  /// [declared] is every private top-level name in the source. Locals are not
  /// included: they move with the body and stay in scope.
  static void _refusePrivateReferences({
    required String body,
    required String source,
    required String rel,
    required String pageName,
  }) {
    final Set<String> declared = <String>{};
    for (final RegExp pattern in <RegExp>[
      // Anchored to column zero. A top-level declaration is never indented,
      // and without this a local inside the body -- `final String _label =
      // ...` -- reads as a top-level private symbol and the body is refused
      // for referring to its own variable.
      RegExp(r'^(?:final|const|var)[ \t]+(?:[\w<>,()\s?]*?[ \t]+)?(_[A-Za-z0-9_]+)\s*=',
          multiLine: true),
      RegExp(r'^(?:[\w<>,()?]+[ \t]+)+(_[A-Za-z0-9_]+)\s*[(=;]',
          multiLine: true),
      RegExp(r'^(?:abstract[ \t]+)?class[ \t]+(_[A-Za-z0-9_]+)\b',
          multiLine: true),
    ]) {
      for (final RegExpMatch match in pattern.allMatches(source)) {
        declared.add(match.group(1)!);
      }
    }
    // The page function itself is private by rule; flagging it would refuse
    // every page there is.
    declared.remove(pageName);
    if (declared.isEmpty) return;

    final Set<String> referenced = <String>{};
    // Where the body's string literals are: a `$` inside one starts an
    // interpolation (`'links#$_generation'`), which reads the name, while a
    // `$` in code is part of a longer identifier (`a$_b`). Excluding every
    // `$` let an interpolated private name through to the web compile.
    final DVDartSourceView view = dvDartSourceView(body);
    bool interpolated(int dollar) =>
        view.code.codeUnitAt(dollar) == 0x24 &&
        view.masked.codeUnitAt(dollar) == 0x20 &&
        (dollar == 0 || body[dollar - 1] != r'\');
    for (final String name in declared) {
      final RegExp use = RegExp(
        '(?<![A-Za-z0-9_.])${RegExp.escape(name)}(?![A-Za-z0-9_])',
      );
      for (final RegExpMatch match in use.allMatches(body)) {
        if (match.start > 0 &&
            body[match.start - 1] == r'$' &&
            !interpolated(match.start - 1)) {
          continue;
        }
        referenced.add(name);
        break;
      }
    }
    if (referenced.isEmpty) return;

    final List<String> sorted = referenced.toList()..sort();
    throw StateError(
      'The body of $pageName in $rel refers to ${sorted.join(', ')}, which '
      'is private to that file. A lowered body is moved into the generated '
      'router and cannot see it there.\n'
      'Annotate a private widget helper with @DVFunctionalWidget() so Dartvel '
      'generates a public widget for it, or make a private constant public so '
      'it can be reached through the page import.',
    );
  }

  /// How many times a file's top-level names have been read: each read runs
  /// multi-line regular expressions over the whole file, so a test can see
  /// that one file is read once however much it declares.
  static int topLevelSymbolScans = 0;

  /// Each file's top-level names by its text, for the generation running now.
  /// A file declaring nine widgets was read nine times, about 0.7 s a read on
  /// one real 25 KB file. The names depend on nothing but the text, so the
  /// text is the key and a remembered answer is the answer a read would give.
  /// Emptied when a generation starts, so it holds one generation's files.
  static final Map<String, Set<String>> _topLevelSymbolsBySource =
      <String, Set<String>>{};

  static Set<String> _topLevelSourceSymbols(String source) {
    final Set<String>? known = _topLevelSymbolsBySource[source];
    if (known != null) return known;
    final Set<String> symbols =
        Set<String>.unmodifiable(_scanTopLevelSourceSymbols(source));
    _topLevelSymbolsBySource[source] = symbols;
    return symbols;
  }

  static Set<String> _scanTopLevelSourceSymbols(String source) {
    topLevelSymbolScans++;
    final symbols = <String>{};
    final declarations = RegExp(
      r'^(?:final|const|var)\s+(?:(?:[A-Za-z_][A-Za-z0-9_<>,()\s?]*?)\s+)?([A-Za-z][A-Za-z0-9_]*)\s*=',
      multiLine: true,
    );
    for (final match in declarations.allMatches(source)) {
      symbols.add(match.group(1)!);
    }
    final typedVariables = RegExp(
      r'^(?:[A-Za-z_][A-Za-z0-9_<>,()\s?]*?\s+)+([A-Za-z][A-Za-z0-9_]*)\s*(?:=|;)',
      multiLine: true,
    );
    for (final match in typedVariables.allMatches(source)) {
      symbols.add(match.group(1)!);
    }
    // A return type may be a record, `(String, int)` or `List<(String,
    // String)>`; one without parentheses in the pattern was never seen, and a
    // widget calling it was emitted unqualified.
    final functions = RegExp(
      r'^(?:(?:[A-Za-z_][A-Za-z0-9_<>, ?]*|[A-Za-z_]*[<(][A-Za-z0-9_<>(), ?]*[>)][?]?)\s+)+([A-Za-z][A-Za-z0-9_]*)\s*\(',
      multiLine: true,
    );
    for (final match in functions.allMatches(source)) {
      symbols.add(match.group(1)!);
    }
    // Classes, enums and mixins. A page that declares its own widget class had
    // that name left unqualified in the lowered body, so it resolved to
    // nothing in the generated file.
    final types = RegExp(
      r'^(?:abstract\s+|sealed\s+|final\s+|base\s+|interface\s+)*'
      r'(?:class|enum|mixin|extension type)\s+(?:const\s+)?(?!const\b)([A-Za-z][A-Za-z0-9_]*)\b',
      multiLine: true,
    );
    for (final match in types.allMatches(source)) {
      symbols.add(match.group(1)!);
    }
    // The scans read lines, not Dart, and a parameter list can look like a
    // declaration: `void onFirstBuild(BuildContext context, Future<void>
    // Function(String) load)` matched as a function named `Function`, and
    // every function type in the file's widgets came out as
    // `void w0.Function(String)`, which does not compile. A reserved word is
    // never a declaration, and `Function` in a type is always dart:core's
    // function type, so none of them is reached through the file's prefix.
    symbols.removeAll(_notDeclarableNames);
    return symbols;
  }

  /// Names never qualified with a source file's prefix: Dart's reserved
  /// words, and `Function`, which in a type is always the function type.
  static const Set<String> _notDeclarableNames = <String>{
    'Function', 'assert', 'break', 'case', 'catch', 'class', 'const',
    'continue', 'default', 'do', 'else', 'enum', 'extends', 'false', 'final',
    'finally', 'for', 'if', 'in', 'is', 'new', 'null', 'rethrow', 'return',
    'super', 'switch', 'this', 'throw', 'true', 'try', 'var', 'void',
    'while', 'with',
  };

  static String _qualifySourceSymbols(
    String expression,
    String alias,
    Set<String> symbols,
  ) =>
      dvQualifySourceSymbols(expression, alias, symbols);

  static void _validateFunctionalWidgetNames(
    List<_FunctionalWidgetEntry> entries,
  ) {
    final byGeneratedName = <String, List<_FunctionalWidgetEntry>>{};
    for (final entry in entries) {
      byGeneratedName
          .putIfAbsent(entry.generatedName, () => <_FunctionalWidgetEntry>[])
          .add(entry);
    }

    final conflicts = byGeneratedName.entries
        .where((entry) => entry.value.length > 1)
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    if (conflicts.isEmpty) return;

    final buffer = StringBuffer()
      ..writeln('Duplicate generated Dartvel widget names found.')
      ..writeln(
        'Each @DVFunctionalWidget function must generate a unique global widget name.',
      );
    for (final conflict in conflicts) {
      buffer.writeln('  ${conflict.key} is generated by:');
      final sources = conflict.value.toList()
        ..sort((a, b) => a.sourcePath.compareTo(b.sourcePath));
      for (final source in sources) {
        buffer.writeln('    - ${source.sourcePath}: ${source.sourceName}()');
      }
    }
    buffer.writeln(
      'Rename the annotated functions so their generated PascalCase widget names are unique.',
    );
    throw StateError(buffer.toString().trimRight());
  }

  static int _matchingParen(String source, int openParen) {
    int depth = 0;
    for (int index = openParen; index < source.length; index++) {
      final char = source[index];
      if (char == '(') depth++;
      if (char == ')') {
        depth--;
        if (depth == 0) return index;
      }
    }
    return -1;
  }

  static String _argumentList(String parameters) {
    if (parameters.trim().isEmpty) return '';
    return _splitTopLevel(parameters).map(_parameterName).join(', ');
  }

  static String _indentGeneratedReturn(String expression) {
    final normalized = expression.trim();
    if (!normalized.contains('\n')) return '  return $normalized;';
    final lines = normalized.split('\n');
    final buffer = StringBuffer('  return ${lines.first.trimRight()}\n');
    for (int index = 1; index < lines.length; index += 1) {
      final suffix = index == lines.length - 1 ? ';' : '';
      buffer.writeln('  ${lines[index].trimRight()}$suffix');
    }
    final generated = buffer.toString();
    return generated.endsWith('\n')
        ? generated.substring(0, generated.length - 1)
        : generated;
  }

  /// Splits a parameter or argument list at its top-level commas.
  ///
  /// A comma inside a string, a list, a map, a set, a call or a type argument
  /// belongs to it. Strings were not skipped, so a default such as
  /// `'Hello Dor, I would like to book.'` was cut in two and the second half
  /// emitted as a parameter of its own (Dor Xtra, 1 Dec 2026). The brace that
  /// opens a named group is not nesting: it starts a part rather than sitting
  /// inside one, and the one closing it has nothing left to close.
  static List<String> _splitTopLevel(String value) {
    final parts = <String>[];
    final current = StringBuffer();
    int depth = 0;
    int index = 0;
    while (index < value.length) {
      final char = value[index];
      if (char == "'" || char == '"') {
        final int end = _stringLiteralEnd(value, index);
        current.write(value.substring(index, end));
        index = end;
        continue;
      }
      if (char == '{' && depth == 0 && current.toString().trim().isEmpty) {
        current.write(char);
        index++;
        continue;
      }
      if ('<([{'.contains(char)) depth++;
      if (')]}'.contains(char) && depth > 0) depth--;
      // `>` closes a type argument, never the arrow of `=>`.
      if (char == '>' && depth > 0 && (index == 0 || value[index - 1] != '=')) depth--;
      if (char == ',' && depth == 0) {
        parts.add(current.toString().trim());
        current.clear();
      } else {
        current.write(char);
      }
      index++;
    }
    final tail = current.toString().trim();
    if (tail.isNotEmpty) parts.add(tail);
    return parts;
  }

  /// The index just past the string literal opening at [start]: single or
  /// triple quoted, raw (`r'...'`, whose `r` is already behind [start]) or
  /// not, with escapes skipped in the non-raw kind.
  static int _stringLiteralEnd(String value, int start) {
    final String quote = value[start];
    final bool raw = start > 0 && value[start - 1] == 'r';
    final bool triple = value.startsWith(quote * 3, start);
    final String close = triple ? quote * 3 : quote;
    int index = start + close.length;
    while (index < value.length) {
      if (!raw && value[index] == '\\') {
        index += 2;
        continue;
      }
      if (value.startsWith(close, index)) return index + close.length;
      index++;
    }
    return value.length;
  }

  static String _parameterName(String parameter) {
    final cleaned = parameter
        .replaceAll('required ', '')
        .replaceAll('covariant ', '')
        .replaceAll(RegExp(r'=.*$'), '')
        .trim();
    final match = RegExp(r'([A-Za-z_][A-Za-z0-9_]*)$').firstMatch(cleaned);
    return match?.group(1) ?? cleaned;
  }

  /// The imports a lowered body needs, rewritten so they resolve from
  /// `lib/dartvel_client/`.
  ///
  /// A relative import is relative to the *page*, and the generated file is in
  /// a different directory: copied across as written it resolves to nothing,
  /// or to something else entirely. Each one becomes a `package:` URI.
  ///
  /// Deferred and aliased imports are skipped: an alias the body used is
  /// already qualified by the lowering, and re-declaring it here would collide.
  static const String _pageBodyMarker =
      '// GENERATED – do not edit. A Dartvel page body.';

  /// The library a lowered page's body is written into.
  ///
  /// Imported only by the router, and only `deferred`, so on the web this
  /// page's code is a part of its own that loadLibrary() fetches.
  ///
  /// Everything in here is imported normally. That is safe because the
  /// library itself is only reachable through the deferred import, and it is
  /// necessary because a const expression cannot name a type through a
  /// deferred prefix -- `const Banner(...)` in a page body is ordinary.
  ///
  /// The page's file comes in under the alias the router gives it, so a
  /// symbol the lowering qualified as `pN.rows` means the same thing here.
  static String _pageBodyLibrary({
    required String rel,
    required String source,
    required String pkgName,
    required String pageImport,
    required String alias,
    required DVFunctionBody body,
    required Set<String> sourceSymbols,
    required String hideModels,
  }) {
    final String code = body.isBlock
        ? _qualifySourceSymbols(body.statements!, alias, sourceSymbols)
        : _indentGeneratedReturn(
            _qualifySourceSymbols(body.expression!, alias, sourceSymbols),
          );
    // By line, in order: two aliases for one library are two imports.
    final Set<String> imports = <String>{
      // The models' names hidden: the body names the application's Post,
      // and these two are the generator's imports, not the page's.
      "import 'package:material_ui/material_ui.dart'$hideModels;",
      "import 'package:dartvel_flutter/dartvel_flutter.dart'${_hideWith(hideModels, 'DV')};",
      // _importsFor leaves dart: libraries to its caller, which for the
      // router meant only dart:async. The body was written against the
      // page's own, so it gets those.
      for (final RegExpMatch m in RegExp(
        r"^\s*import\s+'(dart:[^']+)'([^;]*);",
        multiLine: true,
      ).allMatches(source))
        "import '${m.group(1)}'${m.group(2)};",
      ..._importsFor(source, rel, pkgName),
      "import '$pageImport' as $alias;",
    };
    return '''
$_pageBodyMarker
// ignore_for_file: unnecessary_import, unused_import, duplicate_import, prefer_const_constructors, unnecessary_const${hideModels.isEmpty ? '' : ', $dvUndefinedHiddenName'}
//
// The body of $rel, in a library of its own so the router can import it
// deferred and this page's code is fetched when the page is.
${imports.join('\n')}

Widget dvPageBody(BuildContext context) {
$code
}
''';
  }

  static String _snakeCase(String name) => name
      .replaceAllMapped(
        RegExp(r'(?<=[a-z0-9])([A-Z])'),
        (Match m) => '_${m.group(1)}',
      )
      .toLowerCase();

  static List<String> _importsFor(String source, String rel, String pkgName) {
    final List<String> out = <String>[];
    final String dir = p.dirname(rel).replaceAll('\\', '/');

    for (final RegExpMatch match in RegExp(
      // Either quote: a file written with double quotes is as valid, and its
      // imports were dropped, leaving the copied body's names undefined.
      r"""^\s*import\s+(['"])([^'"]+)\1([^;]*);""",
      multiLine: true,
    ).allMatches(source)) {
      final String uri = match.group(2)!;
      final String suffix = (match.group(3) ?? '').trim();

      if (suffix.contains('deferred')) continue;

      // dart: imports come across as written. The generated file imports
      // dart:async itself, but a widget calling jsonEncode or math.max needs
      // its own dart:convert or dart:math; skipping them left utf8 and
      // jsonEncode undefined in widgets.g.dart. Importing a library twice is
      // only a lint (duplicate_import), which generated files ignore.
      if (uri.startsWith('dart:')) {
        out.add("import '$uri'${suffix.isEmpty ? '' : ' $suffix'};");
        continue;
      }

      // Every caller already imports dartvel_flutter with DV hidden; a bare
      // copy of the source's import would name the same URI twice.
      if (uri == 'package:dartvel_flutter/dartvel_flutter.dart' && suffix.isEmpty) continue;

      if (uri.startsWith('package:')) {
        out.add("import '$uri'${suffix.isEmpty ? '' : ' $suffix'};");
        continue;
      }

      // Relative: resolve against the page's directory, then express it as a
      // package URI from lib/.
      final String resolved =
          p.normalize(p.join(dir, uri)).replaceAll('\\', '/');
      final String fromLib = resolved.replaceFirst(RegExp(r'^lib/'), '');
      out.add(
        "import 'package:$pkgName/$fromLib'${suffix.isEmpty ? '' : ' $suffix'};",
      );
    }
    return out;
  }

  /// [hide] (a ` hide A, B` clause or empty) with [name] added.
  static String _hideWith(String hide, String name) =>
      hide.isEmpty ? ' hide $name' : '$hide, $name';

  static String _generatedWidgetName(String functionName) {
    final stripped =
        functionName.startsWith('_') ? functionName.substring(1) : functionName;
    final words = RegExp(r'[A-Za-z0-9]+')
        .allMatches(stripped)
        .map((match) => match.group(0)!)
        .where((word) => word.isNotEmpty)
        .toList();
    return words
        .map((word) => word[0].toUpperCase() + word.substring(1))
        .join();
  }
}

/// A public Dart identifier for a route.
///
/// A leading underscore — every route under `/_dartvel_admin`, for one —
/// makes the generated member private, so the typed target exists but no
/// application code can reach it.
/// A route's typed target name: lowerCamelCase, so `/next_shift` is
/// `nextShift`.
///
/// It used to be `next_shift`, which Dart's style lint rejects -- and a
/// Flutter project's CI runs `flutter analyze`, where an info is a failure,
/// so an app with an underscore in a page directory failed its own analyzer
/// on code it never wrote. The old name is still emitted, deprecated, for
/// one release; see [_legacyRouteTargetName].
String _routeTargetName(String cleanPath) => _legacyRouteTargetName(cleanPath)
    .replaceAllMapped(
        RegExp(r'_+([A-Za-z0-9])'), (Match m) => m[1]!.toUpperCase())
    .replaceAll('_', '');

/// The name a route's target had before [_routeTargetName] was camel-cased.
/// Where the two differ it is emitted as a deprecated alias for the new one,
/// so `DVRoutes.next_shift` already written keeps compiling.
String _legacyRouteTargetName(String cleanPath) {
  final name = cleanPath
      .replaceAll(RegExp(r'[^A-Za-z0-9_/]'), '')
      .replaceAll('/', '')
      .replaceAll(RegExp(r'^_+'), '')
      .trim();
  if (name.isEmpty) return 'index';
  // An identifier cannot begin with a digit.
  if (RegExp(r'^[0-9]').hasMatch(name)) return 'r$name';
  return name;
}

/// A declared home widget and the shell its generated page is built with.
///
/// Two fields rather than one because they end up in different places. The
/// spec is what the Android and Apple packaging reads, and it lives in core,
/// where `DVPageScaffoldSpec` -- a Flutter type -- cannot follow it. The
/// shell is Dart source, written into the router and needed nowhere else.
class _HomeWidgetEntry {
  const _HomeWidgetEntry({
    required this.spec,
    required this.scaffold,
    this.importPath,
    this.heading,
  });

  final DVHomeWidgetSpec spec;

  /// The title, when the preview page has to carry it itself: a page is
  /// audited for a level-1 heading, and with no bar nothing else names it.
  /// Null when a bar shows it, when the widget brings its own Scaffold -- a
  /// heading above one would break its layout -- or when there is no title.
  final String? heading;

  /// A `const DVPageScaffoldSpec(...)` literal, from the same parser the
  /// pages use on the same argument names.
  final String scaffold;

  /// The library the widget class lives in, or null for a widget function.
  ///
  /// A function becomes a class this generator writes into `widgets.g.dart`,
  /// which the router already imports. A class is the developer's own and
  /// stays where it is, so the router has to import that file or the route
  /// names a type it cannot see -- which is a build failure in a generated
  /// file the developer is told not to edit.
  final String? importPath;
}

class _PageEntry {
  final String importIndex;
  final String className;
  final String publicName;
  final String generatedWidget;
  final String pageScaffold;
  final String route;
  final String directory;

  /// The policy this page declares, or null. Emitted into the route's
  /// redirect so the router refuses before the page builds.
  /// The second factor this page declares, as dvMfaFromSource read it with
  /// no prefix, or null.
  final String? mfa;

  final String? policy;

  /// The middleware keys this page declares, in the order it declared them.
  ///
  /// Order is carried rather than sorted or deduplicated: a maintenance
  /// check behind an auth check sends a signed-out visitor to sign in to an
  /// application that is not serving anybody, so the two orders are
  /// different programs.
  final List<String> middleware;
  final bool isFunctional;
  final String? expressionBody;

  /// The page's body as written, so a block can be lowered rather than
  /// refused.
  final DVFunctionBody? body;
  final Set<String> sourceSymbols;

  /// The prose on this page, for the crawler-visible body.
  final List<String> text;
  final String? loadingAlias;
  final String? errorAlias;

  /// What `@DVPage(sitemap: ...)` said about this route, as the constructor
  /// call to re-emit, or null when the page said nothing. Written into the
  /// router because the build that writes sitemap.xml cannot read a Dart
  /// annotation, and scraping one out of the router with a regular
  /// expression is what published every private route the last time it was
  /// tried.
  /// The sentence `@DVPage(description:)` declares, as a Dart string
  /// literal, or null. Becomes a `buildWebSeo` override on the page class,
  /// so the running page applies it, and the static build reads it back out
  /// of the router for the prerendered file's meta tags.
  final String? description;

  /// `@DVPage(image:)` as a Dart string literal, or null.
  final String? seoImage;

  /// `@DVPage(card:)` as the expression to emit, and whether it is const
  /// (it is not when the card names a builder in the page's deferred file).
  final ({String source, bool isConst})? card;

  final String? sitemap;

  /// A function page's `@DVFunctionalWidget(initServerState: fn)`: the
  /// generated client function its loader calls. Null for none, and for a
  /// class page, whose own `initServerState()` the wrapper calls.
  final String? serverState;

  const _PageEntry({
    this.policy,
    this.mfa,
    this.middleware = const <String>[],
    required this.importIndex,
    required this.className,
    required this.publicName,
    required this.generatedWidget,
    required this.pageScaffold,
    required this.route,
    required this.directory,
    required this.isFunctional,
    this.expressionBody,
    this.body,
    this.sourceSymbols = const <String>{},
    this.text = const <String>[],
    this.description,
    this.seoImage,
    this.card,
    this.sitemap,
    this.loadingAlias,
    this.errorAlias,
    this.serverState,
  });
}

class _FunctionalWidgetEntry {
  final String importPath;
  final String sourcePath;
  final String alias;
  final String sourceName;
  final String generatedName;
  final String parameters;
  final String argumentList;
  final String? expressionBody;

  /// The scanned body, block or expression. [expressionBody] stays for the
  /// doc comment that distinguishes a private input from a public one.
  final DVFunctionBody? body;
  final Set<String> sourceSymbols;

  /// `@DVFunctionalWidget(pageScrollToTop: true)`.
  final bool pageScrollToTop;

  const _FunctionalWidgetEntry({
    this.pageScrollToTop = false,
    required this.importPath,
    required this.sourcePath,
    required this.alias,
    required this.sourceName,
    required this.generatedName,
    required this.parameters,
    required this.argumentList,
    this.expressionBody,
    this.body,
    this.sourceSymbols = const <String>{},
  });

  _FunctionalWidgetEntry copyWith({required String alias}) {
    return _FunctionalWidgetEntry(
      importPath: importPath,
      sourcePath: sourcePath,
      alias: alias,
      sourceName: sourceName,
      generatedName: generatedName,
      parameters: parameters,
      argumentList: argumentList,
      expressionBody: expressionBody,
      body: body,
      sourceSymbols: sourceSymbols,
      pageScrollToTop: pageScrollToTop,
    );
  }


}

/// One parameter of a functional widget.
class _WidgetParameter {
  const _WidgetParameter({
    required this.type,
    required this.name,
    required this.isNamed,
    required this.isRequired,
    this.defaultValue,
  });

  final String type;
  final String name;
  final bool isNamed;
  final bool isRequired;
  final String? defaultValue;

  /// A context is handed over by build rather than by the caller.
  bool get isBuildContext => type == 'BuildContext';
}

/// Each page route's `DVRoutes` member name.
///
/// Derived from the path with its parameters dropped, so `/blog/:id` is
/// `blog`. Where that collides with another page -- `/feed` and `/feed/:post`
/// both reduce to `feed`, which is the shape of every list and its detail
/// page -- the route with parameters takes its parameters on the end:
/// `feedPost`. That used to stop the build, which made a detail page under
/// its own list impossible to write. Routes without parameters claim their
/// names first, so the list keeps the short one whichever file sorts first.
///
/// Two routes still left with one name stop the build, naming both.
Map<String, String> _pageTargetNames(Iterable<String> routes) {
  final List<String> unique = routes.toSet().toList();
  int count(String route) => ':'.allMatches(route).length;
  final List<int> counts = unique.map(count).toSet().toList()..sort();
  // Grouped rather than sorted: List.sort promises no stability, and file
  // order is what decides between two routes with as many parameters.
  final List<String> ordered = <String>[
    for (final int n in counts)
      for (final String route in unique)
        if (count(route) == n) route,
  ];
  final Map<String, String> names = <String, String>{};
  final Map<String, String> claimed = <String, String>{};
  for (final String route in ordered) {
    final List<String> params = RegExp(r':([A-Za-z0-9_]+)')
        .allMatches(route)
        .map((Match m) => m[1]!)
        .toList();
    final String base =
        _routeTargetName(route.replaceAll(RegExp(r'/:[A-Za-z0-9_]+'), ''));
    String name = base;
    if (claimed.containsKey(name) && params.isNotEmpty) {
      name = base +
          params
              .map((String p) => _routeTargetName(p))
              .map((String p) => p[0].toUpperCase() + p.substring(1))
              .join();
    }
    final String? previous = claimed[name];
    if (previous != null) {
      throw StateError(
        'DV-ROUTE-002: Routes $previous and $route both generate '
        'DVRoutes.$name. Rename one of the page directories so the typed '
        'targets differ.',
      );
    }
    claimed[name] = route;
    names[route] = name;
  }
  return names;
}

/// A `_layout.dart` whose class extends `DartvelTabsLayout`.
class _TabsLayout {
  const _TabsLayout({
    required this.dir,
    required this.rel,
    required this.alias,
    required this.className,
    required this.tabs,
  });

  final String dir;
  final String rel;
  final String alias;
  final String className;

  /// The `DVRoutes` members its `tabs` list names, in order.
  final List<String> tabs;
}

/// A tabs layout with its folder's pages sorted into branches.
class _TabsShell {
  const _TabsShell(this.layout, this.branches);

  final _TabsLayout layout;
  final List<_TabsBranch> branches;
}

class _TabsBranch {
  const _TabsBranch(this.root, this.pages);

  /// The page that opens the tab.
  final _PageEntry root;

  /// Every page in the tab, the root included, parents before children.
  final List<_PageEntry> pages;

  /// The page [page] is pushed over, or null for the root.
  _PageEntry? parentOf(_PageEntry page) {
    _PageEntry? parent;
    for (final _PageEntry other in pages) {
      if (identical(other, page)) continue;
      if (!_extendsPath(page.route, other.route)) continue;
      if (parent == null || other.route.length > parent.route.length) {
        parent = other;
      }
    }
    return parent;
  }
}

/// Whether [path] is under [parent], segment by segment.
bool _extendsPath(String path, String parent) =>
    parent == '/' ? path != '/' : path.startsWith('$parent/');

/// The `DVRoutes` members a tabs layout's `static const tabs` list names.
List<String> _declaredTabs(String source, String rel) {
  final RegExpMatch? list = RegExp(
    r'static\s+const\s+(?:List\s*<\s*DVRouteTarget\s*>\s+)?tabs\s*=\s*'
    r'(?:const\s*)?(?:<\s*DVRouteTarget\s*>\s*)?\[([^\]]*)\]',
  ).firstMatch(source);
  if (list == null) {
    throw StateError(
      'DV-ROUTE-005: $rel extends DartvelTabsLayout and declares no '
      '`static const List<DVRouteTarget> tabs = <DVRouteTarget>[...]`. '
      'The tabs are the pages that open each one, in order, named by their '
      'DVRoutes targets.',
    );
  }
  final List<String> entries = list
      .group(1)!
      .split(',')
      .map((String s) => s.trim())
      .where((String s) => s.isNotEmpty)
      .toList();
  return <String>[
    for (final String entry in entries)
      RegExp(r'^DVRoutes\.([A-Za-z_][A-Za-z0-9_]*)$').firstMatch(entry)?[1] ??
          (throw StateError(
            'DV-ROUTE-005: $rel names the tab `$entry`, which is not a '
            'DVRoutes member without parameters.',
          )),
  ];
}

/// The branches of [layout]: one per tab, holding every page in the layout's
/// folder whose path is the tab's or extends it.
_TabsShell _tabsShell(
  _TabsLayout layout,
  List<_PageEntry> pages,
  Map<String, String> names,
) {
  final List<_PageEntry> inFolder = <_PageEntry>[
    for (final _PageEntry e in pages)
      if (e.directory == layout.dir || e.directory.startsWith('${layout.dir}/'))
        e,
  ];
  if (layout.tabs.isEmpty) {
    throw StateError('DV-ROUTE-005: ${layout.rel} names no tabs.');
  }
  final List<_PageEntry> roots = <_PageEntry>[
    for (final String tab in layout.tabs)
      inFolder.firstWhere(
        (_PageEntry e) => names[e.route] == tab && !e.route.contains(':'),
        orElse: () => throw StateError(
          'DV-ROUTE-005: ${layout.rel} names the tab DVRoutes.$tab, which is '
          'not a page without parameters in ${layout.dir}. A tab opens on a '
          'page in the tabs folder.',
        ),
      ),
  ];
  final List<List<_PageEntry>> branches = <List<_PageEntry>>[
    for (final _PageEntry root in roots) <_PageEntry>[root],
  ];
  for (final _PageEntry e in inFolder) {
    if (roots.contains(e)) continue;
    // The tab whose path this page extends most closely.
    int best = -1;
    for (int i = 0; i < roots.length; i++) {
      if (!_extendsPath(e.route, roots[i].route)) continue;
      if (best == -1 || roots[i].route.length > roots[best].route.length) {
        best = i;
      }
    }
    if (best == -1) {
      throw StateError(
        'DV-ROUTE-005: ${e.route} is in ${layout.dir} and under none of the '
        'tabs ${layout.rel} names. Every page in a tabs folder belongs to the '
        'tab whose path it extends; move the page out of the folder or add '
        'its tab.',
      );
    }
    branches[best].add(e);
  }
  for (final List<_PageEntry> branch in branches) {
    // Parents before children, so a nested route is written inside its
    // parent's `routes:`.
    branch.sort((_PageEntry a, _PageEntry b) =>
        '/'.allMatches(a.route).length.compareTo('/'.allMatches(b.route).length));
  }
  return _TabsShell(layout, <_TabsBranch>[
    for (int i = 0; i < roots.length; i++) _TabsBranch(roots[i], branches[i]),
  ]);
}

/// Whether a page's loading or error companion declares its own class.
///
/// A companion written as `@DVFunctionalWidget` does not: its widget class is
/// generated into `widgets.g.dart` instead, and the router names it there.
bool _declaresCompanionClass(File file) {
  final String source = file.readAsStringSync();
  return RegExp(r'^\s*class\s+[A-Za-z_]', multiLine: true).hasMatch(source);
}

/// Whether the project at [root] depends on [package].
bool _dependsOn(String root, String package) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return false;
  final Object? doc = loadYaml(pubspec.readAsStringSync());
  if (doc is! Map) return false;
  return <String>['dependencies', 'dev_dependencies'].any(
      (String section) => doc[section] is Map && (doc[section] as Map).containsKey(package));
}

/// `, splash: const DVStudioSplash(...)` for the project's splash, as the
/// web build writes it, or nothing when the project turned the splash off.
String _studioSplashArg(Map<Object?, Object?> dv, String root) {
  final DVSplash splash = DVSplash.fromConfig(dv, root: root);
  if (!splash.enabled) return '';
  String colour(String hex) =>
      'Color(0xFF${hex.replaceFirst('#', '').toUpperCase()})';
  String quoted(String text) => "'${text.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$').replaceAll('\n', r'\n')}'";
  final List<String> args = <String>[
    'color: ${colour(splash.color)}',
    'darkColor: ${colour(splash.darkColor)}',
    // The names dvWriteWebSplash gives the pictures beside index.html.
    if (splash.image != null) "image: '$dvWebSplashImage'",
    if (splash.darkImage != null) "darkImage: '$dvWebSplashDarkImage'",
    'imageWidth: ${_number(splash.imageWidth ?? 96)}',
    if (splash.progress) 'progressColor: ${colour(splash.progressColor)}',
    if (splash.loadingText case final String text) 'loadingText: ${quoted(text)}',
  ];
  return ', splash: const DVStudioSplash(${args.join(', ')})';
}

/// The splash a device draws while its boot steps run, as a Dart expression:
/// `runtime.DVStudioSplash(...)`, or `null` when the project turned the splash
/// or its loading bar off -- then the launch screen stays until the first
/// frame, as it always has.
///
/// The picture is the launch screen's, at the width the launch screen draws
/// it ([dvSplashLogicalWidth]) and three device pixels to each of those, the
/// densest common screen, never wider than the picture itself. It is carried
/// in the code because a device build has nothing that serves
/// `dartvel-splash.png`, and an icon at that size is a few kilobytes.
String _bootSplashSource(Map<Object?, Object?> dv, String root) {
  final DVSplash splash = DVSplash.fromConfig(dv, root: root);
  if (!splash.enabled || !splash.progress) return 'null';
  String colour(String hex) =>
      'Color(0xFF${hex.replaceFirst('#', '').toUpperCase()})';
  int? width;
  String? carried(File? file) {
    if (file == null) return null;
    try {
      final DVRgbaImage source = dvPngDecode(file.readAsBytesSync());
      final int logical = dvSplashLogicalWidth(splash, source);
      width ??= logical;
      final int pixels = math.min(logical * 3, source.width);
      final int height = math.max(1, (pixels * source.height / source.width).round());
      return base64Encode(dvPngEncode(dvResizeRgba(source, pixels, height)));
    } on DVPngError {
      // The splash step reports a picture it cannot read; the device splash
      // goes without, as the launch screen does.
      return null;
    }
  }

  final String? light = carried(splash.image);
  final String? dark = carried(splash.darkImage);
  final List<String> args = <String>[
    'color: ${colour(splash.color)}',
    'darkColor: ${colour(splash.darkColor)}',
    if (light != null) "imageBytes: base64Decode('$light')",
    if (dark != null) "darkImageBytes: base64Decode('$dark')",
    'imageWidth: ${_number(width ?? splash.imageWidth ?? 96)}',
    'progressColor: ${colour(splash.progressColor)}',
  ];
  return 'runtime.DVStudioSplash(${args.join(', ')})';
}

/// [value] as Dart source: `96`, not `96.0`, for a whole number.
String _number(num value) =>
    value == value.roundToDouble() ? '${value.round()}' : '$value';

/// `studio_documents.g.dart`: every document in the project's studio/
/// directory, as the JSON the file holds.
String _studioDocumentsSource(String root) {
  final Directory studio = Directory(p.join(root, 'studio'));
  final List<File> files = <File>[
    if (studio.existsSync())
      for (final FileSystemEntity e in studio.listSync(recursive: true))
        if (e is File && e.path.endsWith('.json')) e,
  ]..sort((File a, File b) => a.path.compareTo(b.path));
  final StringBuffer out = StringBuffer()
    ..writeln('// GENERATED – do not edit.')
    ..writeln('//')
    ..writeln("// Studio's documents from the project's studio/ files: what was")
    ..writeln('// made in Studio and committed, bundled into this build.')
    ..writeln('library;')
    ..writeln();
  if (files.isEmpty) {
    out.writeln('const List<String> dartvelStudioDocuments = <String>[];');
    return out.toString();
  }
  out.writeln('const List<String> dartvelStudioDocuments = <String>[');
  for (final File file in files) {
    // JSON's string escapes are Dart's, but for the dollar sign.
    out.writeln(
        '  ${jsonEncode(file.readAsStringSync()).replaceAll(r'$', r'\$')},');
  }
  out.writeln('];');
  return out.toString();
}

/// One `@DVBoot` function, lowered for an entry to run.
class DVBootHook {
  DVBootHook({required this.rel, required this.imports, required this.step, required this.entries, required this.uiBound});

  /// The file it was declared in, relative to the project.
  final String rel;

  /// What the lowered step needs imported.
  final Set<String> imports;

  /// A `framework.DVBootStep(...)` expression.
  final String step;

  /// The entry kinds it names; empty for every entry its code can run in.
  final Set<String> entries;

  /// Whether its file imports Flutter, which only the app entry can load.
  final bool uiBound;

  /// Whether the entry of this kind runs it.
  bool runsIn(String kind) => entries.isEmpty || entries.contains(kind);
}

/// The targets `dartvel.startRoutes` may name: each installed platform. The
/// web is not one, since a browser's address is where a page opens.
const Set<String> _startRouteTargets = <String>{
  'linux', 'windows', 'macos', 'android', 'ios', 'fuchsia',
};

Map<String, String> _startRoutes(Object? section, Set<String> pages) {
  if (section == null) return const <String, String>{};
  if (section is! Map) {
    throw StateError('pubspec.yaml dartvel.startRoutes is a map of target to '
        'route, such as {linux: /editor}');
  }
  final List<String> problems = <String>[];
  final Map<String, String> routes = <String, String>{};
  section.forEach((Object? target, Object? route) {
    if (!_startRouteTargets.contains(target)) {
      problems.add('$target is not a target (one of ${_startRouteTargets.join(', ')})');
    } else if (route is! String || !pages.contains(route)) {
      problems.add('$target: $route is not a page route');
    } else {
      routes['$target'] = route;
    }
  });
  if (problems.isNotEmpty) {
    throw StateError('pubspec.yaml dartvel.startRoutes: ${problems.join('; ')}');
  }
  return routes;
}

/// The startup line that writes `dartvel.motion` into `DVMotion.app`, ending
/// in a newline, or '' when the block is absent -- an application that never
/// asked generates exactly what it did before.
///
/// Keys: `enabled`, `hoverLift`, `pressScale`, `tiltDegrees`, `perspective`,
/// `durationMs`, `revealStepMs`, `focusRingColor` (`#RRGGBB`). Each one left
/// out keeps the framework default.
String dvMotionInstallSource(Object? motion) {
  if (motion == null) return '';
  if (motion is! Map) {
    throw StateError('dartvel.motion must be a map of settings.');
  }
  final List<String> fields = <String>[];
  double? number(String key) {
    final Object? value = motion[key];
    if (value == null) return null;
    if (value is num) return value.toDouble();
    throw StateError('dartvel.motion.$key must be a number.');
  }

  final Object? enabled = motion['enabled'];
  if (enabled != null) {
    if (enabled is! bool) throw StateError('dartvel.motion.enabled must be true or false.');
    fields.add('enabled: $enabled');
  }
  for (final String key in <String>['hoverLift', 'pressScale', 'tiltDegrees', 'perspective']) {
    final double? value = number(key);
    if (value != null) fields.add('$key: $value');
  }
  final double? duration = number('durationMs');
  if (duration != null) fields.add('duration: Duration(milliseconds: ${duration.round()})');
  final double? step = number('revealStepMs');
  if (step != null) fields.add('revealStep: Duration(milliseconds: ${step.round()})');
  final Object? ring = motion['focusRingColor'];
  if (ring != null) {
    final String text = ring.toString();
    if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(text)) {
      throw StateError('dartvel.motion.focusRingColor must be a #RRGGBB color.');
    }
    fields.add('focusRingColor: Color(0xFF${text.substring(1).toUpperCase()})');
  }
  return '  DVMotion.app = const DVMotion(${fields.join(', ')});\n';
}

/// The first line of the test/flutter_test_config.dart `dartvel routes`
/// writes; a file without it is the application's own and is never touched.
const String _dvTestConfigMarker =
    '// Written by dartvel routes. Delete this line to keep your own version.';

/// Writes test/flutter_test_config.dart for a project with a test folder and
/// no config of its own: before each test file, every generated page's
/// deferred library is loaded in real time, which a widget test running in
/// fake time cannot do (Flutter 3.50).
void _writeTestConfig(String root, String pkgName) {
  final Directory tests = Directory(p.join(root, 'test'));
  if (!tests.existsSync()) return;
  final File config = File(p.join(tests.path, 'flutter_test_config.dart'));
  if (config.existsSync() &&
      !config.readAsStringSync().startsWith(_dvTestConfigMarker)) {
    return;
  }
  final String text = '''
$_dvTestConfigMarker
//
// flutter test runs testExecutable around every test file in this folder.
// Each generated page is a deferred library, and a widget test runs in fake
// time while, on Flutter 3.50, a deferred load finishes in real time: a page
// a test pumps without loading it first would never leave its loading state.
// So every page's library is loaded here, in real time, first.
import 'dart:async';

import 'package:$pkgName/dartvel_client/dartvel_client.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  await dvLoadDeferredPages(dartvelDeferredPageLoaders);
  await testMain();
}
''';
  if (config.existsSync() && config.readAsStringSync() == text) return;
  config.writeAsStringSync(text);
}

/// The colours `dartvel.theme` may name for each brightness, in the order the
/// generated `DVThemeColors` lists them.
const List<String> _themeColourNames = <String>[
  'background',
  'surface',
  'sunken',
  'text',
  'muted',
  'outline',
  'primary',
  'onPrimary',
];

/// The app root's theme for [brightness] (`light` or `dark`): the framework
/// default, painted in the project's own colours when `dartvel.theme` names
/// any for it.
///
/// A misspelt colour or a colour that is not `#RRGGBB` stops the build. Left
/// out, it would leave that surface in the framework default, which is the
/// bug this setting exists to end: preview cards on a navy site coming up in
/// someone else's black and white.
String _rootThemeSource(Map<Object?, Object?> dv, String brightness) {
  final String base = 'dartvelDefaultTheme(.$brightness)';
  final Object? theme = dv['theme'];
  if (theme == null) return base;
  if (theme is! Map) {
    throw StateError('DV-THEME-001: dartvel.theme must be a map with light and/or dark colours.');
  }
  for (final Object? key in theme.keys) {
    if (key != 'light' && key != 'dark') {
      throw StateError('DV-THEME-001: dartvel.theme.$key is not a brightness; use light or dark.');
    }
  }
  final Object? declared = theme[brightness];
  if (declared == null) return base;
  if (declared is! Map) {
    throw StateError('DV-THEME-001: dartvel.theme.$brightness must be a map of colours '
        '(${_themeColourNames.join(', ')}).');
  }
  for (final Object? key in declared.keys) {
    if (!_themeColourNames.contains(key)) {
      throw StateError('DV-THEME-001: dartvel.theme.$brightness.$key is not a theme colour; '
          'the colours are ${_themeColourNames.join(', ')}.');
    }
  }
  final RegExp hex = RegExp(r'^#?([0-9a-fA-F]{6})$');
  final List<String> args = <String>[
    for (final String name in _themeColourNames)
      if (declared[name] case final Object value)
        switch (hex.firstMatch('$value'.trim())) {
          final RegExpMatch match => '$name: Color(0xFF${match.group(1)!.toUpperCase()})',
          null => throw StateError('DV-THEME-001: dartvel.theme.$brightness.$name is "$value"; '
              'a theme colour is written #RRGGBB.'),
        },
  ];
  if (args.isEmpty) return base;
  return 'dvProjectTheme($base, const DVThemeColors(${args.join(', ')}))';
}

/// The Dart identifier a module id is reached by on `DV.Modules`:
/// `DV.Modules.<getter>`, `<getter>Routes` and `<getter>Functions`. One
/// definition, because the routes and the backend functions are generated
/// by different generators and have to arrive at the same name.
String dvModuleGetterName(String id) {
  final List<String> words = RegExp(r'[A-Za-z0-9]+')
      .allMatches(id)
      .map((RegExpMatch m) => m.group(0)!)
      .toList();
  if (words.isEmpty) return 'module';
  final String first = words.first;
  return <String>[
    first[0].toLowerCase() + first.substring(1),
    ...words.skip(1).map((String w) => w[0].toUpperCase() + w.substring(1)),
  ].join();
}
