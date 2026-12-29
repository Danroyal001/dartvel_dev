import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  final Map<String, DVPageDataResolver> own = <String, DVPageDataResolver>{
    '/': (DVPageRequest request) => const DVPageData(title: 'Posts'),
    '/posts/:slug': (DVPageRequest request) => DVPageData(title: 'Post ${request.params['slug']}'),
  };

  group('dvMountedPageData', () {
    test("puts a module's patterns under its mount", () {
      final Map<String, DVPageDataResolver> mounted = dvMountedPageData('blog', '/journal', own, enabled: (_) => true);
      expect(mounted.keys, unorderedEquals(<String>['/journal', '/journal/posts/:slug']));
    });

    test('at the root mount, the patterns are the module\'s own', () {
      expect(dvMountedPageData('blog', '/', own, enabled: (_) => true).keys, unorderedEquals(<String>['/', '/posts/:slug']));
    });

    test('a resolver still reads its parameters by name', () async {
      final Map<String, DVPageDataResolver> mounted = dvMountedPageData('blog', '/journal', own, enabled: (_) => true);
      final DVPageData? data = await mounted['/journal/posts/:slug']!(
        const DVPageRequest(path: '/journal/posts/rain', pattern: '/journal/posts/:slug', params: <String, String>{'slug': 'rain'}),
      );
      expect(data!.title, 'Post rain');
    });

    test('while the module is switched off, its pages have no data: nothing about it is served', () async {
      bool on = false;
      final Map<String, DVPageDataResolver> mounted = dvMountedPageData('blog', '/journal', own, enabled: (_) => on);
      const DVPageRequest request = DVPageRequest(path: '/journal', pattern: '/journal', params: <String, String>{});
      final DVPageData? off = await mounted['/journal']!(request);
      expect(off!.visibility, DVPageVisibility.hidden);
      on = true;
      expect((await mounted['/journal']!(request))!.title, 'Posts');
    });
  });
}
