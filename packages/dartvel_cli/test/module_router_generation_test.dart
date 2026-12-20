// A mounted module's pages in the parent's router.
//
// Discovery finds them and rebases them; this is the half that makes the
// parent serve them. Without it the routes would be in the index, the
// sitemap and the server's manifest while the running application answered
// its own not-found page -- a crawler follows the link, gets HTML, and sees
// nothing there. That failure was fixed once for generated model pages;
// mounting must not reintroduce it.
import 'dart:io';

import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:dartvel_cli/src/graph/module_mounts.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

const String _page = '''
import 'package:flutter/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';

@DVPage(title: 'Home')
Widget _homePage(BuildContext context) => const DVText('hi');
''';

const String _layout = '''
import 'package:flutter/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';

class const Layout({super.key, required super.child}) extends DartvelLayout {}
''';

const String _productPage = '''
import 'package:flutter/widgets.dart';
import 'package:dartvel_flutter/dartvel_flutter.dart';

@DVPage(title: 'Product')
Widget _productPage(BuildContext context) => const DVText('product');
''';

/// A parent with one page and a module mounted at /store.
Directory? lastParent;

Future<String> generateParent({
  String mount = '/store',
  String deployment = 'embedded',
  String? kind,
  String? surface,
  bool parentLayout = false,
  bool productList = false,
}) async {
  final Directory root = Directory.systemTemp.createTempSync('dartvel_module_router_');
  lastParent = root;
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'pages')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
  File(p.join(root.path, 'lib', 'pages', 'index.page.dart')).writeAsStringSync(_page);
  if (parentLayout) {
    File(p.join(root.path, 'lib', 'pages', '_layout.dart')).writeAsStringSync(_layout);
  }
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('''
name: shopfront
dartvel:
  modules:
    store:
      source: { path: modules/store }
      mount: $mount
      deployment: $deployment
''');

  final Directory module = Directory(p.join(root.path, 'modules', 'store'))..createSync(recursive: true);
  File(p.join(module.path, 'pubspec.yaml')).writeAsStringSync('''
name: store
flutter:
  assets:
    - assets/logo.png
dartvel:
  module:
    id: store${kind == null ? '' : '\n    kind: $kind'}${surface == null ? '' : '\n    surface: $surface'}
''');
  File(p.join(module.path, 'lib', 'pages', 'products', '[id].page.dart'))
    ..createSync(recursive: true)
    ..writeAsStringSync(_productPage);
  if (productList) {
    File(p.join(module.path, 'lib', 'pages', 'products', 'index.page.dart')).writeAsStringSync(_page);
  }

  await ClientGenerator.generate(
    root: root.path,
    pagesDir: 'lib/pages',
    pkgName: 'shopfront',
    buildId: 'b',
    modules: dvDiscoverModuleMounts(root.path),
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
  return File(p.join(root.path, 'lib', 'dartvel_client', 'router.g.dart')).readAsStringSync();
}

void main() {
  // The parent used to build the module's page class bare: no route state, so
  // context.dvParams and context.dvQuery threw a null check on every mounted
  // page; no data loader, SEO or page shell; and none of the parent's layouts,
  // so a module's page had no header and its text no Material style.
  test('a mounted page is drawn as its own route draws it, with the params and query', () async {
    final String router = await generateParent();

    expect(router, contains("m_store.dartvelModulePage('/products/:id', Map<String, String>.from(state.pathParameters), Map<String, String>.from(state.uri.queryParameters)"));
  });

  test('shell: inherit puts the parent\'s layouts around a mounted page, inside its shell', () async {
    final String router = await generateParent(parentLayout: true);

    expect(router, matches(RegExp(r"dartvelModulePage\('/products/:id'[^\n]*outerLayout: \(Widget child\) => l\d+\.Layout\(child: child\)")));
  });

  test('every router offers its pages to a parent that mounts it', () async {
    final String router = await generateParent();

    expect(router, contains('Widget? dartvelModulePage(String pattern, Map<String, String> params, Map<String, String> query, {Widget Function(Widget child)? outerLayout})'));
    expect(router, contains("'/' => _dvViewHomePageGeneratedPage(params, query, const HomePageGeneratedPage(), outerLayout: outerLayout)"));
  });

  test('the parent serves the module\'s page at the mounted path', () async {
    final String router = await generateParent();

    expect(router, contains("import 'package:store/dartvel_client/dartvel_client.dart'"));
    expect(router, contains("path: '/store/products/:id'"));
    // The module's own generated page, not a placeholder: the parent builds
    // what the module's generator made.
    expect(router, contains('ProductPageGeneratedPage()'));
  });

  test('the mounted routes are in the route manifest, so tools can enumerate them', () async {
    final String router = await generateParent();

    final int at = router.indexOf('dartvelRouteManifest');
    expect(at, greaterThan(0));
    final String manifest = router.substring(at);
    expect(manifest, contains("path: '/store/products/:id'"));
    expect(manifest, contains("parameters: <String>['id']"));
    expect(manifest, contains("module: 'store'"), reason: 'a tool can tell whose route it is');
  });

  test('the parent\'s own routes are untouched', () async {
    final String router = await generateParent();

    expect(router, contains("path: '/'"));
    expect(router, contains('HomePageGeneratedPage'));
  });

  test('a module mounted at the root serves its pages there', () async {
    final String router = await generateParent(mount: '/');

    expect(router, contains("path: '/products/:id'"));
  });

  test('a backend-only module adds no routes and no import', () async {
    final String router = await generateParent(deployment: 'backend-only');

    expect(router, isNot(contains('package:store/dartvel_client')));
    expect(router, isNot(contains('/store/products')));
  });

  group('the module registry', () {
    // DV.Modules is documented as having typed <id> accessors the generator
    // emits, and nothing emitted them: the registry was empty in every
    // application, so DV.Modules.store threw for a module the build had
    // just mounted.
    // Both files: the registration is in modules_data.g.dart, which imports
    // core alone so the backend can load it, and the typed accessors stay in
    // modules.g.dart, which is Flutter because a route target is.
    String modulesFile() =>
        File(p.join(lastParent!.path, 'lib', 'dartvel_client',
                'modules_data.g.dart'))
            .readAsStringSync() +
        File(p.join(lastParent!.path, 'lib', 'dartvel_client',
                'modules.g.dart'))
            .readAsStringSync();

    test('each mounted module is registered with its id and mount point', () async {
      await generateParent();
      final String generated = modulesFile();

      expect(generated, contains('void registerDartvelModules()'));
      expect(generated, contains("id: 'store'"));
      expect(generated, contains("mountPath: '/store'"));
    });

    test('the module\'s assets are registered as the paths that find them here', () async {
      await generateParent();

      expect(modulesFile(), contains("assets: const <String, String>{"));
      expect(modulesFile(), contains("'assets/logo.png': 'packages/store/assets/logo.png',"));
    });

    test('a typed accessor reaches it, so DV.Modules.store is the module', () async {
      await generateParent();

      expect(modulesFile(), contains('extension DartvelModules on DVModuleRegistry'));
      expect(modulesFile(), contains("DVModule get store =>"));
    });

    test('the module\'s routes are typed targets, named as the module names them', () async {
      await generateParent();
      final String generated = modulesFile();

      // Named for the route inside the module, not for the mount: the same
      // module mounted elsewhere is the same page, and a name carrying the
      // mount point would change with it.
      expect(generated, contains('class StoreModuleRoutes'));
      expect(generated, contains("DVRouteTarget products({required String id}) => DVRouteTarget('/store/products/\$id');"));
      expect(generated, contains('StoreModuleRoutes get storeRoutes'));
    });

    // /courses and /courses/:slug both reduced to `courses` and stopped the build,
    // so a module could not have a list page with its detail page under it --
    // the shape of every catalogue. The application's own DVRoutes already
    // name the detail page after its parameter; a module's typed routes do too.
    test('a list page and the detail page under it get a name each', () async {
      await generateParent(productList: true);
      final String generated = modulesFile();

      expect(generated, contains("DVRouteTarget get products => const DVRouteTarget('/store/products');"));
      expect(generated, contains("DVRouteTarget productsId({required String id}) => DVRouteTarget('/store/products/\$id');"));
    });

    test('a module mounted elsewhere keeps the names and moves the paths', () async {
      await generateParent(mount: '/shop');

      expect(modulesFile(), contains("DVRouteTarget products({required String id}) => DVRouteTarget('/shop/products/\$id');"));
    });

    test('a backend-only module is registered too: it has no pages, not no existence', () async {
      await generateParent(deployment: 'backend-only');

      expect(modulesFile(), contains("id: 'store'"));
    });

    test('the runtime registers them, rather than leaving it to the application', () async {
      await generateParent();
      final String runtime =
          File(p.join(lastParent!.path, 'lib', 'dartvel_client', 'dartvel_runtime.dart')).readAsStringSync();

      expect(runtime, contains('registerDartvelModules()'));
    });

    test('a described API is reached as its own calls, not as a DVModule',
        () async {
      // The specification writes DV.Modules.vendorErp.getOrder(id: '1024').
      // A module generated from a document has no pages, no models and no
      // backend, so the registry entry is nothing an application wants and
      // the calls are everything it wants.
      await generateParent(kind: 'describedApi');
      final String generated = modulesFile();

      expect(generated, contains("import 'package:store/store.dart'"));
      expect(generated, contains('StoreApi get store => const StoreApi();'));
      expect(generated, isNot(contains("DVModule get store =>")));
      // And its types are not re-exported into the barrel every page
      // imports. A module generated from somebody's document names its
      // types after their domain, and one of those colliding with a model
      // would be an ambiguous import in every page.
      expect(generated, isNot(contains("export 'package:store/store.dart'")));
    });

    test('a wrapped foreign source is reached as its surface class', () async {
      // dartvel add pub:textkit writes a module whose pubspec names the
      // class the application calls: DV.Modules.store.slug(...), with the
      // environment chosen inside the module when the app is compiled.
      await generateParent(kind: 'dartPackage', surface: 'StoreModule');
      final String generated = modulesFile();

      expect(generated, contains("import 'package:store/store.dart'"));
      expect(generated,
          contains('StoreModule get store => const StoreModule();'));
      expect(generated, isNot(contains('DVModule get store =>')));
    });
  });
}

