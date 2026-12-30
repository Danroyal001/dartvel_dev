// A module switched off in Studio takes its pages away (404) and, once
// Flutter runs, its links and cards. The captured page -- taken at build time
// with every module on -- still carried them: a "Blog" link in the menu and a
// card on the home page, dead for a reader without scripts and for a crawler,
// and gone the moment the app took the page over. The capture marks what a
// module contributed (data-dv-module), and the one render function leaves out
// what a module that is off contributed.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart' show dvPurgeRenderedPages;
import 'package:test/test.dart';

const String _shell = '<!DOCTYPE html><html><head><meta charset="UTF-8">'
    '<title>app</title></head><body></body></html>';

const String _captured = '<nav><a href="/">Site</a>'
    '<a data-dv-module="blog" href="/blog" title="Blog" aria-label="Blog">Blog</a>'
    '<a data-dv-module="contact" href="/contact" title="Contact" aria-label="Contact">Contact</a></nav>'
    '<main><h1>Welcome</h1>'
    '<div data-dv-module="blog"><p>Latest <span>posts</span></p><div><p>nested</p></div></div>'
    '<p>Our own words</p></main>';

Future<void> _mount(List<String> ids) async {
  dvModuleRegistry.resetForTesting();
  for (final String id in ids) {
    dvModuleRegistry.register(
      id: id,
      mountPath: '/$id',
      config: const <String, Object?>{'deployment': 'embedded', 'version': '1.0.0'},
    );
  }
  await dvModuleRegistry.boot(DVMemoryModuleStateStore());
}

void main() {
  tearDown(() {
    dvModuleRegistry.resetForTesting();
    dvPurgeRenderedPages();
  });

  group('data-dv-off', moduleOffAttributeTests);

  group('dvWithoutModules', () {
    test('leaves out each element a switched-off module contributed, whole', () {
      final String out = dvWithoutModules(_captured, (String id) => id == 'blog');
      expect(out, isNot(contains('Blog')));
      expect(out, isNot(contains('/blog')));
      expect(out, isNot(contains('Latest')));
      expect(out, isNot(contains('nested')));
      expect(out, contains('<a data-dv-module="contact" href="/contact"'));
      expect(out, contains('<h1>Welcome</h1>'));
      expect(out, contains('<p>Our own words</p></main>'));
      // The nested div closed where it should: nothing of the page after it is lost.
      expect(out, endsWith('<p>Our own words</p></main>'));
    });

    test('nothing off is the same text', () {
      expect(identical(dvWithoutModules(_captured, (String _) => false), _captured), isTrue);
    });

    test('a page with no marks is the same text', () {
      const String plain = '<main><h1>Hi</h1></main>';
      expect(identical(dvWithoutModules(plain, (String _) => true), plain), isTrue);
    });

    test('marks on the aria-hidden layer go too', () {
      const String layer = '<div class="dvp" aria-hidden="true"><i id="dvp1" data-dv-module="blog"></i>'
          '<img id="dvp2" data-dv-module="blog" src="/a.png" alt=""><i id="dvp3"></i></div>';
      final String out = dvWithoutModules(layer, (String id) => id == 'blog');
      expect(out, '<div class="dvp" aria-hidden="true"><i id="dvp3"></i></div>');
    });
  });

  group('dvRenderRoutePage', () {
    const DVRoutePage page = DVRoutePage(route: '/', title: 'Home', html: _captured);

    test("a registered module that is off has what it contributed left out", () async {
      await _mount(<String>['blog', 'contact']);
      await dvModuleRegistry.disable('blog');
      final String out = dvRenderRoutePage(_shell, page);
      expect(out, isNot(contains('href="/blog"')));
      expect(out, isNot(contains('Latest')));
      expect(out, contains('href="/contact"'));
      expect(out, contains('Welcome'));
    });

    test('switched back on, it is back', () async {
      await _mount(<String>['blog', 'contact']);
      await dvModuleRegistry.disable('blog');
      await dvModuleRegistry.enable('blog');
      final String out = dvRenderRoutePage(_shell, page);
      expect(out, contains('href="/blog"'));
      expect(out, contains('Latest'));
    });

    test('a module the process never registered is not taken for off (the static build)', () {
      dvModuleRegistry.resetForTesting();
      final String out = dvRenderRoutePage(_shell, page);
      expect(out, contains('href="/blog"'));
      expect(out, contains('href="/contact"'));
    });

    test("off for one tenant is off in that tenant's pages only", () async {
      await _mount(<String>['blog', 'contact']);
      await dvModuleRegistry.disable('blog', tenant: 'acme');
      final String acme = const DVTenants().withTenant('acme', () => dvRenderRoutePage(_shell, page));
      expect(acme, isNot(contains('href="/blog"')));
      expect(dvRenderRoutePage(_shell, page), contains('href="/blog"'));
    });
  });
}

// With a module off, the server says so on the page (`data-dv-off`), so the
// SSR-first stylesheet moves what follows the module's card to where the app
// draws it then (ssr_first_layout.dart): no gap, and no jump at the handover.
void moduleOffAttributeTests() {
  const DVRoutePage page = DVRoutePage(route: '/', title: 'Home', html: _captured);

  test('the page names each registered module that is off, sorted', () async {
    await _mount(<String>['contact', 'blog', 'gallery']);
    await dvModuleRegistry.disable('gallery');
    await dvModuleRegistry.disable('blog');
    expect(dvRenderRoutePage(_shell, page), contains('<html data-dv-off="blog gallery">'));
  });

  test('with every module on, the page names none', () async {
    await _mount(<String>['blog', 'contact']);
    expect(dvRenderRoutePage(_shell, page), isNot(contains('data-dv-off')));
  });

  test('dvWithOffModulesMarked keeps the attributes the html tag had', () {
    expect(
      dvWithOffModulesMarked('<!DOCTYPE html><html lang="en"><head></head></html>', <String>['blog']),
      '<!DOCTYPE html><html data-dv-off="blog" lang="en"><head></head></html>',
    );
    expect(dvWithOffModulesMarked('<html><body></body></html>', const <String>[]), '<html><body></body></html>');
  });
}
