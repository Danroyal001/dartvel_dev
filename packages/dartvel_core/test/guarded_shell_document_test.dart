// The page a signed-in reader is sent for a guarded route the build could not
// capture.
//
// The build never captured guarded routes, so the server wrote the route's
// title over string literals scraped from its source: `canCreate`, `]}` and
// `studioUrl` as paragraphs, no links, no navigation (Dartvel Cloud's 25
// signed-in pages, 31 Dec 2026). What it gets instead is a document in the
// app's shell: the signed-in pages as links, the route's declared title as
// its heading and its declared description, and nothing taken from source.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  group('dvSignedInNavigation', () {
    test('lists every top-level guarded page by its title, in route order', () {
      final Map<String, String> navigation = dvSignedInNavigation(
        guarded: <String>['/apps', '/builds', '/settings'],
        titles: <String, String>{'/apps': 'Apps', '/builds': 'Builds', '/settings': 'Settings'},
      );
      expect(navigation, <String, String>{'/apps': 'Apps', '/builds': 'Builds', '/settings': 'Settings'});
    });

    test('leaves out routes with a parameter, nested routes and public routes', () {
      final Map<String, String> navigation = dvSignedInNavigation(
        guarded: <String>['/apps', '/apps/:slug', '/apps/new', '/account/security'],
        titles: <String, String>{
          '/apps': 'Apps',
          '/apps/:slug': 'App',
          '/apps/new': 'New app',
          '/account/security': 'Security',
          '/pricing': 'Pricing',
        },
      );
      expect(navigation.keys, <String>['/apps']);
    });

    test('a guarded page with no declared title is named from its path', () {
      final Map<String, String> navigation =
          dvSignedInNavigation(guarded: <String>['/api-tokens'], titles: const <String, String>{});
      expect(navigation, <String, String>{'/api-tokens': 'Api tokens'});
    });
  });

  group('dvGuardedShellDocument', () {
    String document() => dvGuardedShellDocument(
          route: '/apps',
          title: 'Apps',
          description: 'Your apps: open one in Studio, or create a new one.',
          navigation: <String, String>{'/apps': 'Apps', '/builds': 'Builds', '/settings': 'Settings'},
        );

    test('has the signed-in pages as real links in a named navigation landmark', () {
      final String html = document();
      expect(html, contains('<nav aria-label="Pages">'));
      expect(html, contains('<a href="/builds">Builds</a>'));
      expect(html, contains('<a href="/settings">Settings</a>'));
    });

    test('marks the page the reader is on', () {
      expect(document(), contains('<a href="/apps" aria-current="page">Apps</a>'));
    });

    test('heads the page with its declared title and says its declared description', () {
      final String html = document();
      expect(html, contains('<h1>Apps</h1>'));
      expect(html, contains('<p>Your apps: open one in Studio, or create a new one.</p>'));
      expect(html.indexOf('<nav'), lessThan(html.indexOf('<main')));
    });

    test('escapes what it is given', () {
      final String html = dvGuardedShellDocument(
        route: '/x',
        title: '<script>alert(1)</script>',
        description: 'A & B',
        navigation: <String, String>{'/x"onclick="y': 'Odd'},
      );
      expect(html, isNot(contains('<script>')));
      expect(html, contains('A &amp; B'));
      expect(html, isNot(contains('"onclick="')));
    });

    test('no description, no empty paragraph; no navigation, no empty landmark', () {
      final String html = dvGuardedShellDocument(route: '/x', title: 'X', navigation: const <String, String>{});
      expect(html, isNot(contains('<p>')));
      expect(html, isNot(contains('<nav')));
      expect(html, contains('<h1>X</h1>'));
    });

    test('renders through the one route-page path as the page body', () {
      const String shell = '<!DOCTYPE html><html><head><title>App</title></head><body></body></html>';
      final String page = dvRenderRoutePage(
        shell,
        DVRoutePage(route: '/apps', title: 'Apps', html: document()),
      );
      expect(page, contains('href="/builds"'));
      expect(page, contains('<h1>Apps</h1>'));
    });
  });
}
