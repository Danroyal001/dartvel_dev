import 'package:dartvel_cli/src/build/static_seo.dart';
import 'package:test/test.dart';
void main() {
  test('a page without metadata cannot borrow the following sitemap metadata', () {
    const router = '''
class Plain extends DartvelPage {
  DVPageScaffoldSpec get pageScaffold => const DVPageScaffoldSpec();
}
class Sitemap extends DartvelPage {
  DVPageScaffoldSpec get pageScaffold => const DVPageScaffoldSpec(title: 'Sitemap');
  SeoProps buildWebSeo(Object p, Object q) => const SeoProps(description: 'Public pages');
}
GoRoute(path: '/plain', pageBuilder: (c,s) => const Plain());
GoRoute(path: '/sitemap', pageBuilder: (c,s) => const Sitemap());
''';
    expect(dvRouteTitles(router), {'/sitemap':'Sitemap'});
    expect(dvRouteDescriptions(router), {'/sitemap':'Public pages'});
  });
}
