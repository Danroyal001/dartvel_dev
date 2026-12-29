// What a module contributed keeps its mark through the build.
//
// A module's contribution to a slot (the menu link a DVModuleLink names, a
// DVModuleCard, a DVModuleRecordSection) travels as the semantics identifier
// `dartvel:module|<id>`, which the capture reads as the node's module. The
// document must carry the id, or the server cannot leave the contribution
// out once the module is switched off in Studio, and serves a dead "Blog"
// link the app no longer shows.
import 'package:dartvel_cli/src/build/semantic_html.dart';
import 'package:test/test.dart';

void main() {
  test("a module's link carries the module on its anchor", () {
    expect(
      dvSemanticHtml(const <DVSemanticNode>[
        DVSemanticNode(href: '/blog', label: 'Blog', module: 'blog'),
      ]),
      '<a data-dv-module="blog" href="/blog" title="Blog" aria-label="Blog">Blog</a>',
    );
  });

  test('a link of the application has no mark', () {
    expect(
      dvSemanticHtml(const <DVSemanticNode>[DVSemanticNode(href: '/about', label: 'About')]),
      isNot(contains('data-dv-module')),
    );
  });

  test("a module's card is one element around what it holds", () {
    expect(
      dvSemanticHtml(const <DVSemanticNode>[
        DVSemanticNode(module: 'blog', children: <DVSemanticNode>[
          DVSemanticNode(headingLevel: 2, label: 'Latest posts'),
          DVSemanticNode(label: 'Rain in Uyo'),
        ]),
      ]),
      '<div data-dv-module="blog">\n<h2>Latest posts</h2>\n<p>Rain in Uyo</p>\n</div>',
    );
  });

  test('the module is read from the capture', () {
    final DVSemanticNode node = DVSemanticNode.fromJson(const <String, Object?>{'href': '/blog', 'label': 'Blog', 'module': 'blog'});
    expect(node.module, 'blog');
  });

  test('an id that is not a plain word is not written into an attribute', () {
    expect(
      dvSemanticHtml(const <DVSemanticNode>[
        DVSemanticNode(href: '/blog', label: 'Blog', module: 'x" onclick="y'),
      ]),
      '<a href="/blog" title="Blog" aria-label="Blog">Blog</a>',
    );
  });
}
