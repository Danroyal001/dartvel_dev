// A module's card in the SSR-first layout: its words and link are the
// document's (marked data-dv-module by the capture), but its surface is a
// piece of the aria-hidden layer. With the link left out while the module is
// switched off, the surface stayed: an empty card on the home page. Each
// piece painted inside a module's contribution at every width carries the
// mark too, so it goes with it.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Map<String, Object?> _text(String text, List<num> rect) => <String, Object?>{
      'k': 't', 'r': rect, 'z': 2, 's': true, 'text': text,
      'runs': <Map<String, Object?>>[<String, Object?>{'t': text, 'f': 'Inter', 'fs': 16, 'fw': 400, 'c': '#111111'}],
      'al': 'left', 'lines': 1, 'lh': 24, 'nw': true,
    };

Map<String, Object?> _box(List<num> rect, String colour) =>
    <String, Object?>{'k': 'b', 'r': rect, 'z': 1, 's': true, 'bg': colour, 'rad': <num>[16, 16, 16, 16]};

Map<String, Object?> _width(int width, List<Map<String, Object?>> items, List<Map<String, Object?>> controls) => <String, Object?>{
      'width': width,
      'height': 800,
      'light': <String, Object?>{'width': width, 'height': 800, 'items': items},
      'controls': controls,
    };

const String _doc = '<h1>Welcome</h1>\n'
    '<a data-dv-module="blog" href="/blog" title="Blog" aria-label="Blog">Blog</a>\n'
    '<a href="/about" title="About" aria-label="About">About</a>\n'
    '<div data-dv-module="gallery">\n<p>Photos</p>\n</div>\n';

String _layout() => dvSsrFirstLayout(_doc, <String, Object?>{
      'widths': <Map<String, Object?>>[
        for (final int width in <int>[390, 1366])
          _width(width, <Map<String, Object?>>[
            _text('Welcome', <num>[20, 20, 300, 40]),
            _box(<num>[20, 100, 300, 120], '#eeeeee'), // the blog card
            _text('Blog', <num>[44, 124, 100, 24]),
            _box(<num>[20, 300, 300, 120], '#dddddd'), // the about card
            _text('About', <num>[44, 324, 100, 24]),
            _box(<num>[20, 500, 300, 120], '#cccccc'), // the gallery card
            _text('Photos', <num>[44, 524, 100, 24]),
          ], <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/blog', 'name': 'Blog', 'r': <num>[20, 100, 300, 120]},
            <String, Object?>{'k': 'a', 'href': '/about', 'name': 'About', 'r': <num>[20, 300, 300, 120]},
            <String, Object?>{'k': 'm', 'name': 'gallery', 'r': <num>[20, 500, 300, 120]},
          ]),
      ],
    });

void main() {
  test("a surface painted inside a module's link carries the module", () {
    final String out = _layout();
    final List<String> marked = RegExp(r'<i id="(dvp\d+)" data-dv-module="blog"></i>').allMatches(out).map((Match m) => m.group(1)!).toList();
    expect(marked, hasLength(1));
    // It is the blog card's surface: its background is the blog card's colour.
    expect(out, matches(RegExp('#${marked.single}\\{[^}]*#eeeeee')));
  });

  test("a surface painted inside a module's card carries the module", () {
    expect(RegExp(r'<i id="dvp\d+" data-dv-module="gallery"></i>').allMatches(_layout()), hasLength(1));
  });

  test("the application's own surfaces carry none", () {
    expect(RegExp('data-dv-module=').allMatches(_layout()), hasLength(4)); // the two in the document, the two surfaces
  });

  test('left out with the module, nothing of it remains in the page', () {
    final String out = dvWithoutModules(_layout(), (String id) => id == 'blog' || id == 'gallery');
    expect(out, isNot(contains('href="/blog"')));
    expect(out, isNot(contains('Photos')));
    expect(RegExp('<i id="dvp').allMatches(out), hasLength(1)); // the about card's surface
    expect(out, contains('href="/about"'));
  });
}
