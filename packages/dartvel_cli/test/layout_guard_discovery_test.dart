// Layout and guard discovery had no test at all, which a mistake proved: a
// glob pattern was briefly turned into a literal `$pagesDir/**/_layout.dart`
// by an escaping slip, so nothing matched — and the entire suite still passed.
//
// A generator that finds nothing does not fail. It emits a smaller file, and
// the application loses its layouts without a single error.
import 'dart:io';

import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:dartvel_cli/src/graph/module_mounts.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Future<Directory> _project(Map<String, String> files) async {
  final root = await Directory.systemTemp.createTemp('dartvel_layouts_');
  files.forEach((relative, contents) {
    final file = File('${root.path}/$relative');
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(contents);
  });
  File('${root.path}/pubspec.yaml').writeAsStringSync('name: shop\n');
  return root;
}

void main() {
  rootGuardTests();
  generatedRouterGuardTests();
  nestedLayoutOrderTests();
  functionPageCompanionTests();

  group('layout and guard discovery', () {
    test('finds a nested layout and a guard', () async {
      final root = await _project({
        'lib/pages/index.page.dart':
            "import 'package:dartvel_core/dartvel.dart';\n"
            '@DVPage()\nWidget _index() => const Placeholder();\n',
        'lib/pages/_layout.dart': 'class RootLayout {}\n',
        'lib/pages/blog/_layout.dart': 'class BlogLayout {}\n',
        'lib/pages/blog/_guard.dart': 'class BlogGuard {}\n',
      });
      try {
        final layouts = discoverLayouts(root: root.path, pagesDir: 'lib/pages');
        final guards = discoverGuards(root: root.path, pagesDir: 'lib/pages');

        // Two layouts and one guard exist; finding fewer means the pattern
        // matched nothing, which is the failure this test exists for.
        expect(layouts, hasLength(2), reason: 'root and blog layouts');
        expect(guards, hasLength(1), reason: 'the blog guard');
      } finally {
        root.deleteSync(recursive: true);
      }
    });

    test('a project with no layouts finds none, without failing', () async {
      final root = await _project({
        'lib/pages/index.page.dart': 'const x = 1;\n',
      });
      try {
        expect(discoverLayouts(root: root.path, pagesDir: 'lib/pages'),
            isEmpty);
      } finally {
        root.deleteSync(recursive: true);
      }
    });
  });
}

// Appended: the root guard case, which had no handling at all. `**/` requires
// at least one directory, so a `_guard.dart` sitting directly in pagesDir was
// never matched — and a guard for the whole application is the most likely one
// anybody writes.
// And the half that matters: the generator has to use the discovery, not a
// second copy of the glob. It had its own `**/_guard.dart` inline, so the
// helper was fixed, its tests passed, and the generated router still ignored
// a guard over the whole application -- which is authorisation that silently
// does nothing.
void generatedRouterGuardTests() {
  group('a root guard in the generated router', () {
    test('every page is behind it', () async {
      final root = await _project({
        'lib/pages/index.page.dart':
            "import 'package:dartvel_core/dartvel.dart';\n"
            '@DVPage()\nWidget _index() => const Placeholder();\n',
        'lib/pages/_guard.dart':
            "import 'package:flutter/widgets.dart';\n"
            'Future<String?> guard(BuildContext c, Object s) async => null;\n',
      });
      try {
        Directory('${root.path}/lib/dartvel_client').createSync(recursive: true);
        await ClientGenerator.generate(
          root: root.path,
          pagesDir: 'lib/pages',
          pkgName: 'shop',
          buildId: 'b',
          modules: const <DVModuleMount>[],
          backendHost: '127.0.0.1',
          backendPort: 3000,
          devBackendHost: 'http://localhost:3000',
          prodBackendHost: 'https://example.com',
          apiBasePath: '/api',
          envFiles: const <String>[],
          seoSiteName: 'app',
          seoTitle: 'app',
          seoDesc: 'app',
          seoImage: '',
          seoTwitter: '',
          defaultTransition: 'none',
          durationMs: 200,
          curve: 'linear',
          normalizeTrailing: true,
          notFoundRedirect: '/',
          plugins: const <String>[],
          ota: false,
          dv: YamlMap(),
        );

        final String router =
            File('${root.path}/lib/dartvel_client/router.g.dart')
                .readAsStringSync();
        expect(router, contains('_guard.dart'));
        expect(router, contains('.guard(context, state)'));
      } finally {
        root.deleteSync(recursive: true);
      }
    });
  });
}

void rootGuardTests() {
  group('a guard at the root of pagesDir', () {
    test('is discovered, the way a root layout already was', () async {
      final root = await _project({
        'lib/pages/index.page.dart': 'const x = 1;\n',
        'lib/pages/_guard.dart': 'class AppGuard {}\n',
      });
      try {
        expect(
          discoverGuards(root: root.path, pagesDir: 'lib/pages')
              .map((f) => f.path.split('/').last),
          <String>['_guard.dart'],
        );
      } finally {
        root.deleteSync(recursive: true);
      }
    });


    test('a file is discovered once, however the glob behaves', () async {
      // The root file is added by name and `**/` is supposed not to match it.
      // That held locally and did not hold on CI, where the same _guard.dart
      // came back twice -- a duplicated guard runs twice, and a duplicated
      // layout wraps the page twice. The invariant is the file, not the glob.
      final root = await _project({
        'lib/pages/index.page.dart': 'const x = 1;\n',
        'lib/pages/_guard.dart': 'class AppGuard {}\n',
        'lib/pages/_layout.dart': 'class AppLayout {}\n',
        'lib/pages/blog/_guard.dart': 'class BlogGuard {}\n',
      });
      try {
        for (final List<File> found in <List<File>>[
          discoverGuards(root: root.path, pagesDir: 'lib/pages'),
          discoverLayouts(root: root.path, pagesDir: 'lib/pages'),
        ]) {
          final List<String> paths =
              found.map((File f) => f.absolute.path).toList();
          expect(paths.toSet(), hasLength(paths.length),
              reason: 'no path may appear twice');
        }
      } finally {
        root.deleteSync(recursive: true);
      }
    });

    test('a root layout is still discovered alongside nested ones', () async {
      final root = await _project({
        'lib/pages/_layout.dart': 'class RootLayout {}\n',
        'lib/pages/blog/_layout.dart': 'class BlogLayout {}\n',
      });
      try {
        expect(
          discoverLayouts(root: root.path, pagesDir: 'lib/pages'),
          hasLength(2),
        );
      } finally {
        root.deleteSync(recursive: true);
      }
    });
  });
}

// A nested layout belongs inside its parent's. The chain was built root first
// and then wrapped outward, so the deepest layout ended up outermost: a docs
// sidebar under lib/pages/docs/_layout.dart drew around the site header from
// the root layout, and the header scrolled inside the sidebar's content area.
void nestedLayoutOrderTests() {
  group('nested layouts in the generated router', () {
    test('the root layout wraps the nested one', () async {
      final root = await _project({
        'lib/pages/docs/intro.dart':
            "import 'package:dartvel_core/dartvel.dart';\n"
            '@DVPage()\nWidget _intro() => const Placeholder();\n',
        'lib/pages/_layout.dart':
            'class RootLayout extends DartvelLayout {}\n',
        'lib/pages/docs/_layout.dart':
            'class DocsLayout extends DartvelLayout {}\n',
      });
      try {
        Directory('${root.path}/lib/dartvel_client').createSync(recursive: true);
        await ClientGenerator.generate(
          root: root.path,
          pagesDir: 'lib/pages',
          pkgName: 'shop',
          buildId: 'b',
          modules: const <DVModuleMount>[],
          backendHost: '127.0.0.1',
          backendPort: 3000,
          devBackendHost: 'http://localhost:3000',
          prodBackendHost: 'https://example.com',
          apiBasePath: '/api',
          envFiles: const <String>[],
          seoSiteName: 'app',
          seoTitle: 'app',
          seoDesc: 'app',
          seoImage: '',
          seoTwitter: '',
          defaultTransition: 'none',
          durationMs: 200,
          curve: 'linear',
          normalizeTrailing: true,
          notFoundRedirect: '/',
          plugins: const <String>[],
          ota: false,
          dv: YamlMap(),
        );

        final String router =
            File('${root.path}/lib/dartvel_client/router.g.dart')
                .readAsStringSync();
        final String wrapped = RegExp(r'final ownLayouts = layout \? ([^;]+) : seoWrapped;')
            .firstMatch(router)!
            .group(1)!;
        final String rootAlias = RegExp(r"_layout\.dart' as (l\d+);")
            .allMatches(router)
            .map((Match m) => m.group(0)!)
            .firstWhere((String s) => !s.contains('docs/'))
            .split(' as ')
            .last
            .replaceAll(';', '');
        expect(wrapped, startsWith('$rootAlias.RootLayout(child: '));
        expect(wrapped, contains('.DocsLayout(child: seoWrapped)'));
        // The page sits in its own scroll view under the layouts, so a
        // layout that gives it an Expanded over a bottom bar still lets a
        // plain tall page scroll (PR #516 follow-up).
        expect(router, contains('child: DVPageBody(child: loaderWrapped)'));
      } finally {
        root.deleteSync(recursive: true);
      }
    });

    // `class const DocsLayout({super.key, required super.child}) extends
    // DartvelLayout` is how the scaffold and the samples write a layout, and
    // the pattern that finds one looked for `class DocsLayout extends`. The
    // layout was skipped with a warning and every page under it rendered
    // bare.
    test(
      'a layout written with a primary constructor wraps its pages',
      () async {
        final root = await _project({
          'lib/pages/docs/intro.dart':
              "import 'package:dartvel_core/dartvel.dart';\n"
              '@DVPage()\nWidget _intro() => const Placeholder();\n',
          'lib/pages/_layout.dart':
              'class const RootLayout({super.key, '
              'required super.child}) extends DartvelLayout {}\n',
          'lib/pages/docs/_layout.dart':
              'class const DocsLayout({\n'
              '  super.key,\n  required super.child,\n'
              '}) extends DartvelLayout {}\n',
        });
        try {
          Directory('${root.path}/lib/dartvel_client')
              .createSync(recursive: true);
          await ClientGenerator.generate(
            root: root.path,
            pagesDir: 'lib/pages',
            pkgName: 'shop',
            buildId: 'b',
            modules: const <DVModuleMount>[],
            backendHost: '127.0.0.1',
            backendPort: 3000,
            devBackendHost: 'http://localhost:3000',
            prodBackendHost: 'https://example.com',
            apiBasePath: '/api',
            envFiles: const <String>[],
            seoSiteName: 'app',
            seoTitle: 'app',
            seoDesc: 'app',
            seoImage: '',
            seoTwitter: '',
            defaultTransition: 'none',
            durationMs: 200,
            curve: 'linear',
            normalizeTrailing: true,
            notFoundRedirect: '/',
            plugins: const <String>[],
            ota: false,
            dv: YamlMap(),
          );

          final String router = File(
            '${root.path}/lib/dartvel_client/router.g.dart',
          ).readAsStringSync();
          final String wrapped = RegExp(r'final ownLayouts = layout \? ([^;]+) : seoWrapped;')
              .firstMatch(router)!
              .group(1)!;
          expect(wrapped, contains('.RootLayout(child: '));
          expect(wrapped, contains('.DocsLayout(child: seoWrapped)'));
        } finally {
          root.deleteSync(recursive: true);
        }
      },
    );
  });
}

// A page's loading and error companions, for a function page.
//
// They were wired for class pages only, while `dartvel create` writes
// index.loading.dart and index.error.dart beside a function page. Every new
// application shipped two files the router never imported.
void functionPageCompanionTests() {
  group('loading and error companions of a function page', () {
    test('are what the route shows while it loads and when it fails', () async {
      final root = await _project({
        'lib/pages/about.dart':
            "import 'package:dartvel_core/dartvel.dart';\n"
            '@DVPage()\nWidget _aboutPage(BuildContext context) => const Placeholder();\n',
        'lib/pages/about.loading.dart':
            'class AboutPageLoading extends StatelessWidget {}\n',
        'lib/pages/about.error.dart':
            'class AboutPageError extends StatelessWidget {}\n',
      });
      try {
        Directory('${root.path}/lib/dartvel_client').createSync(recursive: true);
        await ClientGenerator.generate(
          root: root.path,
          pagesDir: 'lib/pages',
          pkgName: 'shop',
          buildId: 'b',
          modules: const <DVModuleMount>[],
          backendHost: '127.0.0.1',
          backendPort: 3000,
          devBackendHost: 'http://localhost:3000',
          prodBackendHost: 'https://example.com',
          apiBasePath: '/api',
          envFiles: const <String>[],
          seoSiteName: 'app',
          seoTitle: 'app',
          seoDesc: 'app',
          seoImage: '',
          seoTwitter: '',
          defaultTransition: 'none',
          durationMs: 200,
          curve: 'linear',
          normalizeTrailing: true,
          notFoundRedirect: '/',
          plugins: const <String>[],
          ota: false,
          dv: YamlMap(),
        );

        final String router =
            File('${root.path}/lib/dartvel_client/router.g.dart')
                .readAsStringSync();
        expect(router, contains("import 'package:shop/pages/about.loading.dart' as pl0;"));
        expect(router, contains("import 'package:shop/pages/about.error.dart' as pe0;"));
        expect(router, contains('loading: pl0.AboutPageLoading(),'));
        expect(router, contains('error: pe0.AboutPageError(),'));
      } finally {
        root.deleteSync(recursive: true);
      }
    });
  });
}
