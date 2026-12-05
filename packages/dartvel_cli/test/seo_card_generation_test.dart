// Link-preview cards are SEO settings: `dartvel.seo.card` is the global
// value, `@DVPage(card:)` and `@DVPage(image:)` the page's, and the router
// generator carries both into the same SeoProps the page's title and
// description travel in, so the running app merges them the way it merges
// every SEO field. The merge itself is DVSeoCard.merge's (dartvel_core) and
// SeoProps.merge's (dartvel_flutter); this pins what only the generator does.
import 'dart:io';

import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Future<Directory> _generate(Map<String, String> pages,
    {Map<String, Object?> dv = const <String, Object?>{}}) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_seo_card_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'dartvel_client'))
      .createSync(recursive: true);
  pages.forEach((String name, String source) {
    File(p.join(root.path, 'lib', 'pages', name))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(source);
  });
  await ClientGenerator.generate(
    root: root.path,
    pagesDir: 'lib/pages',
    pkgName: 'shop_app',
    buildId: 'test-build',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    devBackendHost: 'http://localhost:3000',
    prodBackendHost: 'https://api.example.test',
    apiBasePath: '/api',
    envFiles: const <String>[],
    seoSiteName: 'Shop',
    seoTitle: 'Shop',
    seoDesc: 'Shop',
    seoImage: '',
    seoTwitter: '',
    defaultTransition: 'fade',
    durationMs: 200,
    curve: 'easeInOut',
    normalizeTrailing: true,
    notFoundRedirect: '',
    plugins: const <String>[],
    ota: false,
    dv: YamlMap.wrap(dv),
  );
  return root;
}

String _page(String name, String annotation, {String extra = ''}) => '''
import 'package:dartvel_core/dartvel.dart';
import 'package:flutter/widgets.dart';

$extra
$annotation
Widget ${name}Page(BuildContext context) => const SizedBox.shrink();
''';

String _router(Directory root) => File(
        p.join(root.path, 'lib', 'dartvel_client', 'router.g.dart'))
    .readAsStringSync();

void main() {
  test('dartvel.seo.card is the global card in the default SEO', () async {
    final Directory root = await _generate(
      <String, String>{'index.dart': _page('home', '@DVPage()')},
      dv: <String, Object?>{
        'seo': <String, Object?>{
          'card': <String, Object?>{
            'eyebrow': 'Open source',
            'background': '#0B1020',
            'layout': 'text',
          },
        },
      },
    );
    final String router = _router(root);
    final int defaults = router.indexOf('const _defaultSeo = SeoProps(');
    expect(defaults, isNot(-1));
    expect(
        router.substring(defaults, router.indexOf(');', defaults)),
        contains("card: DVSeoCard(layout: DVSeoCardLayout.text, "
            "eyebrow: 'Open source', background: 0xff0b1020)"));
  });

  test('no dartvel.seo.card, no global card: the built-in defaults apply',
      () async {
    final Directory root = await _generate(
        <String, String>{'index.dart': _page('home', '@DVPage()')});
    final String router = _router(root);
    final int defaults = router.indexOf('const _defaultSeo = SeoProps(');
    expect(router.substring(defaults, router.indexOf(');', defaults)),
        isNot(contains('card:')));
  });

  test('a misspelt dartvel.seo.card key stops generation', () async {
    expect(
      () => _generate(
        <String, String>{'index.dart': _page('home', '@DVPage()')},
        dv: <String, Object?>{
          'seo': <String, Object?>{
            'card': <String, Object?>{'eyebrw': 'x'},
          },
        },
      ),
      throwsA(anything),
    );
  });

  test('@DVPage(image:, card:) reach the page SEO, beside its description',
      () async {
    final Directory root = await _generate(<String, String>{
      'index.dart': _page('home', '@DVPage()'),
      'pricing.dart': _page('pricing', '''
@DVPage(
  title: 'Pricing',
  description: 'Plans for every team.',
  card: DVSeoCard(eyebrow: 'Pricing', layout: DVSeoCardLayout.text),
)'''),
      'launch.dart': _page('launch', '''
@DVPage(title: 'Launch', image: 'images/launch-card.png')'''),
      'quiet.dart': _page('quiet', '''
@DVPage(title: 'Quiet', card: const DVSeoCard(enabled: false))'''),
    });
    final String router = _router(root);
    expect(
        router,
        contains("const SeoProps(description: 'Plans for every team.', "
            "card: DVSeoCard(eyebrow: 'Pricing', layout: DVSeoCardLayout.text))"));
    expect(router,
        contains("const SeoProps(imageUrl: 'images/launch-card.png')"));
    expect(router,
        contains('const SeoProps(card: DVSeoCard(enabled: false))'));
    // The description reader the static build uses still finds the sentence.
    expect(router, contains("SeoProps(description: 'Plans for every team.'"));
  });

  test('a page card drawn by its own widget calls the page file\'s function '
      'once the page has loaded', () async {
    final Directory root = await _generate(<String, String>{
      'index.dart': _page('home', '@DVPage()'),
      'launch.dart': _page(
        'launch',
        "@DVPage(title: 'Launch', card: DVSeoCard(builder: launchCard))",
        extra: '''
Widget launchCard(BuildContext context, Object card) => const SizedBox();
''',
      ),
    });
    final String router = _router(root);
    // Not const: the page's library is deferred, and its function is called
    // only when the card is drawn, after the page has loaded.
    expect(
        router,
        matches(RegExp(r'SeoProps\(card: DVSeoCard\(builder: '
            r'\(BuildContext context, DVSeoCardContent card\) => '
            r'p\d+\.launchCard\(context, card\)\)\)')));
  });
}
