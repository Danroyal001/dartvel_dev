// SSR-first in the app's own look: the document the server sends is laid out
// the way the app's first frame draws the page, from the paint snapshot the
// build's capture took at each width, so the handover changes nothing a
// visitor can see. The document itself stays what it was: same elements,
// same text, same order.
import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart' show dvDocumentField;
import 'package:test/test.dart';

Map<String, Object?> _text(String text, List<num> rect,
        {int z = 1,
        bool scrolls = true,
        String colour = '#111111',
        String? family = 'Inter',
        num size = 16,
        int weight = 400,
        List<Map<String, Object?>>? runs}) =>
    <String, Object?>{
      'k': 't',
      'r': rect,
      'z': z,
      's': scrolls,
      'text': text,
      'runs': runs ??
          <Map<String, Object?>>[
            <String, Object?>{'t': text, 'f': family, 'fs': size, 'fw': weight, 'c': colour},
          ],
      'al': 'left',
      'lines': 1,
      'lh': 24,
      'nw': true,
    };

Map<String, Object?> _box(List<num> rect, String colour, {int z = 0, bool scrolls = false}) =>
    <String, Object?>{'k': 'b', 'r': rect, 'z': z, 's': scrolls, 'bg': colour, 'rad': <num>[8, 8, 8, 8]};

Map<String, Object?> _width(int width, List<Map<String, Object?>> items,
        {List<Map<String, Object?>>? dark, List<Map<String, Object?>> controls = const <Map<String, Object?>>[]}) =>
    <String, Object?>{
      'width': width,
      'height': 800,
      'light': <String, Object?>{'width': width, 'height': 800, 'items': items},
      if (dark != null) 'dark': <String, Object?>{'width': width, 'height': 800, 'items': dark},
      'controls': controls,
    };

Map<String, Object?> _capture(List<Map<String, Object?>> widths) =>
    <String, Object?>{'widths': widths};

/// The text of [html] with every tag taken out: what find and a crawler read.
String _visibleText(String html) => html
    .replaceAll(RegExp(r'<style[^>]*>.*?</style>', dotAll: true), '')
    .replaceAll(RegExp(r'<div class="dvp"[^>]*>.*?</div>', dotAll: true), '')
    .replaceAll(RegExp('<[^>]+>'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

const String _doc = '<h1>Ship faster</h1>\n<p>Build once. Run everywhere.</p>\n'
    '<a href="/pricing" title="See pricing" aria-label="See pricing">See pricing</a>\n';

void main() {
  group('dvSsrFirstLayout', () {
    test('keeps the document: same text, same elements, same order', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Ship faster', <num>[20, 100, 350, 40]),
            _text('Build once.', <num>[20, 150, 200, 24]),
            _text('Run everywhere.', <num>[20, 174, 200, 24]),
          ]),
        ]),
      );
      expect(_visibleText(out), _visibleText(_doc));
      expect(out, contains('<h1>'));
      expect(out, matches(RegExp(r'<a [^>]*href="/pricing"')));
      expect(out.indexOf('Ship faster'), lessThan(out.indexOf('Build once.')));
    });

    test('places each painted paragraph at its box, in its own style', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Ship faster', <num>[20, 100, 350, 40], size: 32, weight: 700, colour: '#0a0a0a'),
          ]),
        ]),
      );
      final RegExpMatch run = RegExp(r'<h1><span id="(dvr\d+)">Ship faster</span></h1>').firstMatch(out)!;
      final String id = run.group(1)!;
      expect(out, contains('#$id{'));
      expect(RegExp('#$id\\{[^}]*left:20px;top:100px;width:350px;height:40px').hasMatch(out), isTrue,
          reason: out);
      expect(RegExp('#$id[^{]*\\{[^}]*font:700 32px/24px "Inter"').hasMatch(out), isTrue);
      expect(RegExp('#$id[^{]*\\{[^}]*color:#0a0a0a').hasMatch(out), isTrue);
    });

    test('a sentence the app splits into two paragraphs is two runs', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Build once.', <num>[20, 150, 200, 24]),
            _text('Run everywhere.', <num>[20, 174, 200, 24]),
          ]),
        ]),
      );
      expect(RegExp(r'<p><span id="dvr\d+">Build once\.</span> <span id="dvr\d+">Run everywhere\.</span></p>')
          .hasMatch(out), isTrue, reason: out);
    });

    test('text the app does not paint stays for readers, hidden from the eye', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[_text('Ship faster', <num>[20, 100, 350, 40])]),
        ]),
      );
      expect(out, contains('<span class="dvu">Build once. Run everywhere.</span>'));
      expect(out, contains('.dvu{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%)'));
    });

    test('between two captured widths every box moves linearly', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          // Centred: left = (W - 300) / 2.
          _width(400, <Map<String, Object?>>[_text('Ship faster', <num>[50, 100, 300, 40])]),
          _width(1000, <Map<String, Object?>>[_text('Ship faster', <num>[350, 100, 300, 40])]),
        ]),
      );
      final String id = RegExp(r'<span id="(dvr\d+)">Ship faster').firstMatch(out)!.group(1)!;
      expect(out, contains('#$id{left:calc(-150px + 50vw);top:100px;width:300px;height:40px'));
    });

    test('something on screen at one width only switches at the midpoint', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(400, <Map<String, Object?>>[_text('Ship faster', <num>[50, 100, 300, 40])]),
          _width(1000, <Map<String, Object?>>[]),
        ]),
      );
      final String id = RegExp(r'<span id="(dvr\d+)">Ship faster').firstMatch(out)!.group(1)!;
      expect(out, contains('@media (min-width:700px){'));
      final String after = out.substring(out.indexOf('@media (min-width:700px){'));
      expect(after, contains('#$id{display:none}'));
    });

    test('a link is placed at its own box, its text inside it', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('See pricing', <num>[40, 300, 100, 20], z: 5),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/pricing', 'name': 'See pricing', 'r': <num>[20, 290, 140, 40]},
          ]),
        ]),
      );
      final RegExpMatch link = RegExp(r'<a id="(dva\d+)" href="/pricing"[^>]*><span id="(dvr\d+)">').firstMatch(out)!;
      expect(out, contains('#${link.group(1)}{left:20px;top:290px;width:140px;height:40px'));
      // Relative to the link: 40 - 20, 300 - 290.
      expect(out, contains('#${link.group(2)}{left:20px;top:10px;width:100px;height:20px'));
    });

    test('two links to the same page are told apart by their names', () {
      // A menu link and a button further down both go to /pricing; the
      // semantics host lists the button first at this width.
      const String doc = '<nav><a href="/pricing" title="Pricing" aria-label="Pricing">Pricing</a></nav>\n'
          '<p><a href="/pricing" title="See plans" aria-label="See plans">See plans</a></p>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Pricing', <num>[300, 20, 60, 20], z: 1),
            _text('See plans', <num>[40, 700, 100, 20], z: 2),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/pricing', 'name': 'See plans', 'r': <num>[20, 690, 140, 40]},
            <String, Object?>{'k': 'a', 'href': '/pricing', 'name': 'Pricing', 'r': <num>[290, 10, 80, 40]},
          ]),
        ]),
      );
      final List<String> links = RegExp(r'<a id="(dva\d+)"').allMatches(out).map((RegExpMatch m) => m.group(1)!).toList();
      expect(out, contains('#${links[0]}{left:290px;top:10px'));
      expect(out, contains('#${links[1]}{left:20px;top:690px'));
    });

    test('a link with nothing painted in its box is not placed: a closed menu', () {
      // The semantics host reports a box for a link in a menu that is laid
      // out but invisible; placed, it would sit on top of the page and take
      // its clicks and its Tab stops.
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Ship faster', <num>[20, 100, 350, 40], z: 1),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/pricing', 'name': 'See pricing', 'r': <num>[20, 100, 200, 40]},
          ]),
        ]),
      );
      final String link = RegExp(r'<a id="(dva\d+)"').firstMatch(out)!.group(1)!;
      expect(out, contains('#$link{display:none}'));
    });

    test('a button whose box is the whole screen is not placed over the page: the page shell\'s scroll button', () {
      // sigmadev.digital at 1366 (3.47.10): the page shell's "To the bottom"
      // node covers the screen on the semantics host and has no words of its
      // own painted. Everything painted lies inside its box, so it counted as
      // painted, was placed above the page, and took every click on the
      // header links and the hero's buttons.
      const String doc = '<p><strong role="button" aria-label="To the bottom"><span>To the bottom</span></strong></p>\n'
          '<a href="/pricing" title="See pricing" aria-label="See pricing">See pricing</a>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(1366, <Map<String, Object?>>[
            _box(<num>[0, 0, 1366, 800], '#ffffff'),
            _text('See pricing', <num>[600, 20, 90, 24], z: 2, scrolls: false),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'b', 'name': 'To the bottom', 'r': <num>[0, 0, 1366, 800]},
            <String, Object?>{'k': 'a', 'href': '/pricing', 'name': 'See pricing', 'r': <num>[590, 10, 110, 44]},
          ]),
        ]),
      );
      final String button = RegExp(r'<strong [^>]*id="(dva\d+)"').firstMatch(out)!.group(1)!;
      final String link = RegExp(r'<a id="(dva\d+)"').firstMatch(out)!.group(1)!;
      expect(out, isNot(contains('#$button{left:0px;top:0px')), reason: 'not laid over the page');
      expect(out, matches(RegExp('<strong id="$button"[^>]*class="dvf"|<strong[^>]*class="dvf"[^>]*id="$button"')),
          reason: 'kept for readers, a Tab stop that shows itself when focused');
      expect(out, contains('#$link{left:590px;top:10px'));
    });

    test('a button with words whose box is the whole screen is placed at its words, not over the page', () {
      // dartvel.dev on main after 3.50.10: the header's "Search the site"
      // button merged its node into the page's (a Semantics that is not a
      // container), so on the semantics host its box was the whole screen,
      // while the app paints its word "Search" in the header. Having words of
      // its own it was placed at that box, pinned and lifted above every
      // control, and the server page took no click anywhere at 1366.
      const String doc = '<p><strong role="button" aria-label="Search the site"><span>Search</span> the site</strong></p>\n'
          '<a href="/pricing" title="See pricing" aria-label="See pricing">See pricing</a>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(1366, <Map<String, Object?>>[
            _box(<num>[0, 0, 1366, 800], '#ffffff'),
            _text('Search', <num>[932, 25, 48, 20], z: 2, scrolls: false),
            _text('See pricing', <num>[600, 300, 90, 24], z: 3),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'b', 'name': 'Search the site', 'r': <num>[0, 0, 1366, 800], 's': false},
            <String, Object?>{'k': 'a', 'href': '/pricing', 'name': 'See pricing', 'r': <num>[590, 290, 110, 44]},
          ]),
        ]),
      );
      final String button = RegExp(r'<strong [^>]*id="(dva\d+)"').firstMatch(out)!.group(1)!;
      final String link = RegExp(r'<a id="(dva\d+)"').firstMatch(out)!.group(1)!;
      expect(out, isNot(matches(RegExp('#$button\\{left:0px;top:0px'))), reason: 'not laid over the page');
      expect(out, contains('#$button{left:932px;top:25px;width:48px;height:20px'), reason: 'at its words');
      expect(out, contains('#$link{left:590px;top:290px'));
    });

    test('a menu link off screen at a width does not take the same words painted elsewhere', () {
      // "Tools" is a header link (in a closed menu at 390) and a footer
      // heading. At 390 only the heading is painted; the link must not claim
      // it, or the link becomes a zero-size Tab stop and the heading loses
      // its text.
      const String doc = '<nav><a href="/tools" aria-label="Tools">Tools</a></nav>\n'
          '<footer><h3>Tools</h3></footer>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Tools', <num>[20, 2000, 40, 15], z: 3),
          ]),
          _width(1366, <Map<String, Object?>>[
            _text('Tools', <num>[600, 20, 40, 20], z: 2, scrolls: false),
            _text('Tools', <num>[20, 1500, 40, 15], z: 3),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/tools', 'name': 'Tools', 'r': <num>[598, 18, 44, 24]},
          ]),
        ]),
      );
      final String link = RegExp(r'<a id="(dva\d+)"').firstMatch(out)!.group(1)!;
      final String heading = RegExp(r'<h3><span id="(dvr\d+)">Tools').firstMatch(out)!.group(1)!;
      // At 390 (the first range) the link is not on screen, and the heading
      // is where the app paints it: 2000 px down at 390, 1500 at 1366.
      expect(out, contains('#$link{display:none}'));
      expect(out, contains('#$heading{left:20px;top:calc(2199.8px + -51.23vw)'));
    });

    test('a menu link laid out below its panel\'s fold does not take a shorter link\'s words painted elsewhere', () {
      // dartvel.dev docs at 1024 and 1366: the side menu scrolls on its own,
      // so "Privacy and erasure" has a box (below the panel's fold) and
      // nothing painted. It took the footer's "Privacy" (its words are in
      // its own), the footer link lost its text, and "Privacy" was painted
      // as a picture of text under an empty link.
      const String doc = '<nav><a href="/docs/privacy" aria-label="Privacy and erasure">Privacy and erasure</a></nav>\n'
          '<footer><a href="/privacy" aria-label="Privacy">Privacy</a></footer>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(1366, <Map<String, Object?>>[
            _text('Privacy', <num>[712, 3320, 50, 20], z: 3),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/docs/privacy', 'name': 'Privacy and erasure', 'r': <num>[32, 991, 142, 31]},
            <String, Object?>{'k': 'a', 'href': '/privacy', 'name': 'Privacy', 'r': <num>[708, 3314, 58, 32]},
          ]),
        ]),
      );
      final String footer = RegExp(r'<a id="(dva\d+)" href="/privacy"[^>]*><span id="(dvr\d+)">Privacy</span>').firstMatch(out)!.group(2)!;
      expect(out, contains('#$footer{left:4px;top:6px'), reason: 'the footer link keeps its own painted words');
      expect(out, isNot(contains('content:"Privacy"')), reason: 'no picture of the words');
    });

    test('selectable text (a code sample) is the document\'s own text at its box, not a picture of it', () {
      // dartvel.dev's docs draw code with SelectableText, which the snapshot
      // reports as an editable ('e'). Only 't' paragraphs were matched, so
      // every code sample was drawn as CSS content: not selectable, and
      // Ctrl+F found it only in the hidden copy.
      const String doc = '<h2>Write a policy class</h2>\n<pre><code>// lib/policies/order_policy.dart\n'
          'class OrderPolicy {}</code></pre>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(1366, <Map<String, Object?>>[
            _text('Write a policy class', <num>[344, 560, 400, 32]),
            <String, Object?>{
              ..._text('// lib/policies/order_policy.dart\nclass OrderPolicy {}', <num>[344, 635, 552, 48]),
              'k': 'e', 'nw': null, 'lines': 2,
              'runs': <Object?>[
                <String, Object?>{'t': '// lib/policies/order_policy.dart\n', 'f': 'JetBrains Mono', 'fs': 13, 'fw': 400, 'c': '#888888'},
                <String, Object?>{'t': 'class OrderPolicy {}', 'f': 'JetBrains Mono', 'fs': 13, 'fw': 400, 'c': '#2f6bff'},
              ],
            },
          ]),
        ]),
      );
      expect(out, isNot(contains('content:"// lib')), reason: 'not a picture of the code');
      expect(out, isNot(contains('<span class="dvu">// lib')), reason: 'not hidden from the eye');
      final String run = RegExp(r'<code><span id="(dvr\d+)"').firstMatch(out)!.group(1)!;
      expect(out, contains('#$run{left:344px;top:635px'));
    });

    test('a clip at one width does not stay on at the next width, where nothing clips the text', () {
      // dartvel.dev's docs menu: at 1024 x 768 "Sync and offline" sits at
      // the bottom edge of the menu panel and is clipped by it; at 1366 x 900
      // it is whole. The 1366 style was written without a clip-path, which
      // left the 1024 one in force: the item was cut in half at every wider
      // width.
      const String doc = '<p>Sync and offline</p>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(1024, <Map<String, Object?>>[
            <String, Object?>{..._text('Sync and offline', <num>[32, 760, 117, 21]), 'cl': <num>[32, 760, 149, 768]},
          ]),
          _width(1366, <Map<String, Object?>>[
            _text('Sync and offline', <num>[32, 765, 117, 21]),
          ]),
        ]),
      );
      final String run = RegExp(r'<span id="(dvr\d+)">Sync and offline').firstMatch(out)!.group(1)!;
      final int clipped = out.indexOf('clip-path:inset(0px 0px 13px 0px)');
      expect(clipped, greaterThan(0), reason: 'clipped at 1024');
      final int wide = out.indexOf('@media (min-width:1366px)');
      final String after = wide < 0 ? out.substring(clipped + 1) : out.substring(wide);
      expect(after, matches(RegExp('#$run[,{][^}]*clip-path:(none|initial|unset)|[^}]*#$run\\{[^}]*clip-path:(none|initial|unset)')),
          reason: 'the clip is lifted where the text is whole');
    });

    test('a box with a shape is clipped to it: a logo drawn as a path', () {
      final String out = dvSsrFirstLayout(
        '<a href="/" aria-label="Home">Home</a>\n',
        _capture(<Map<String, Object?>>[
          _width(1366, <Map<String, Object?>>[
            <String, Object?>{
              'k': 'b', 'r': <num>[163, 22, 24, 24], 'z': 1, 's': false,
              'g': 'linear-gradient(135deg,#7c3aed 0%,#2f6bff 100%)',
              'shape': <String, Object?>{'d': 'M0 0L24 0L24 24Z M6 6L12 6L12 12Z', 'eo': true},
            },
          ]),
        ]),
      );
      expect(out, contains('clip-path:path(evenodd,"M0 0L24 0L24 24Z M6 6L12 6L12 12Z")'));
    });

    test('a shape cannot carry anything but path data into the stylesheet', () {
      final String out = dvSsrFirstLayout(
        '<p>x</p>\n',
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            <String, Object?>{
              'k': 'b', 'r': <num>[0, 0, 24, 24], 'z': 1, 's': false, 'bg': '#000000',
              'shape': <String, Object?>{'d': 'M0 0"}</style><script>alert(1)</script>', 'eo': false},
            },
          ]),
        ]),
      );
      expect(out, isNot(contains('<script>')));
      expect(out, isNot(contains('alert(1)')));
    });

    test('a link whose box was not found keeps its painted text on screen', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('See pricing', <num>[40, 300, 100, 20], z: 5),
          ]),
        ]),
      );
      final String link = RegExp(r'<a id="(dva\d+)"').firstMatch(out)!.group(1)!;
      final String run = RegExp(r'<span id="(dvr\d+)">See pricing').firstMatch(out)!.group(1)!;
      expect(out, isNot(contains('#$link{display:none}')));
      expect(out, contains('#$run{left:40px;top:300px'));
    });

    test('what a narrower width pinned is placed again, not left pinned, at the next', () {
      // At 400 the link has no box and its text is pinned like an app bar; at
      // 1000 the link has a box and its text sits inside it. The wider range
      // comes later in the stylesheet, so it has to undo the narrower one.
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(400, <Map<String, Object?>>[
            _text('See pricing', <num>[40, 300, 100, 20], z: 5, scrolls: false),
          ]),
          _width(1000, <Map<String, Object?>>[
            _text('See pricing', <num>[40, 300, 100, 20], z: 5),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/pricing', 'name': 'See pricing', 'r': <num>[20, 290, 140, 40]},
          ]),
        ]),
      );
      final String id = RegExp(r'<span id="(dvr\d+)">See pricing').firstMatch(out)!.group(1)!;
      final String wide = out.substring(out.indexOf('@media (min-width:700px){'));
      expect(RegExp('#$id\\{[^}]*position:absolute').hasMatch(wide), isTrue, reason: wide);
    });

    test('only what a later range changes is written again', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(400, <Map<String, Object?>>[_text('Ship faster', <num>[50, 100, 300, 40])]),
          _width(1000, <Map<String, Object?>>[_text('Ship faster', <num>[350, 100, 300, 40])]),
        ]),
      );
      final String id = RegExp(r'<span id="(dvr\d+)">Ship faster').firstMatch(out)!.group(1)!;
      // Always on screen, always in the page: no display or position to say.
      expect(RegExp('#$id\\{[^}]*(display|position):').hasMatch(out), isFalse, reason: out);
    });

    test('a z-index that does not change is written once', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(400, <Map<String, Object?>>[_text('Ship faster', <num>[50, 100, 300, 40], z: 7)]),
          _width(1000, <Map<String, Object?>>[_text('Ship faster', <num>[350, 100, 300, 40], z: 9)]),
          _width(1600, <Map<String, Object?>>[_text('Ship faster', <num>[650, 100, 300, 40], z: 9)]),
        ]),
      );
      final String id = RegExp(r'<span id="(dvr\d+)">Ship faster').firstMatch(out)!.group(1)!;
      // One line from 400 to 1600 (centred): one placement, and the z-index
      // the nearer capture has.
      expect(RegExp('#$id\\{left:').allMatches(out).length, 2, reason: out);
      expect(RegExp('#$id\\{[^}]*z-index:9').allMatches(out).length, 1);
    });

    test('what is below the fold is placed by a second stylesheet after the document', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Ship faster', <num>[20, 100, 350, 40]),
            _text('See pricing', <num>[20, 5000, 100, 20]),
          ]),
        ]),
      );
      final String top = RegExp(r'<span id="(dvr\d+)">Ship faster').firstMatch(out)!.group(1)!;
      final String deep = RegExp(r'<span id="(dvr\d+)">See pricing').firstMatch(out)!.group(1)!;
      final List<RegExpMatch> styles = RegExp(r'<style class="dvl-style">(.*?)</style>', dotAll: true).allMatches(out).toList();
      expect(styles, hasLength(2));
      expect(styles.first.group(1), contains('#$top{'));
      expect(styles.first.group(1), isNot(contains('#$deep{')));
      expect(styles.last.group(1), contains('#$deep{'));
      expect(out.indexOf(styles.last.group(0)!), greaterThan(out.indexOf('See pricing')));
      // Until it arrives, what it places is off the screen, not in the way.
      expect(styles.first.group(1), contains('.dvl [id^=dvr]{position:absolute;left:-99999px'));
    });

    test('boxes and images are drawn by an aria-hidden layer that is not text', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _box(<num>[0, 0, 390, 800], '#ffffff'),
            <String, Object?>{'k': 'i', 'r': <num>[10, 10, 32, 32], 'z': 1, 's': false, 'src': 'assets/logo.png', 'fit': 'contain'},
            <String, Object?>{'k': 'i', 'r': <num>[50, 10, 32, 32], 'z': 2, 's': false, 'src': 'javascript:alert(1)', 'fit': 'contain'},
            _text('\u{e5d2}', <num>[350, 10, 24, 24], z: 3, family: 'MaterialIcons'),
          ]),
        ]),
      );
      final String layer = RegExp(r'<div class="dvp" aria-hidden="true">.*?</div>', dotAll: true).firstMatch(out)!.group(0)!;
      expect(layer, contains('src="assets/logo.png"'));
      expect(layer, isNot(contains('javascript')));
      expect(layer, isNot(contains('\u{e5d2}')), reason: 'decorative text is CSS content, not text');
      expect(out, contains('content:"\\e5d2 "'));
      expect(RegExp(r'#dvp\d+\{[^}]*background-color:#ffffff').hasMatch(out) ||
          RegExp(r'#dvp\d+[^{]*\{[^}]*background-color:#ffffff').hasMatch(out), isTrue);
      expect(out, contains('position:fixed'), reason: 'pinned, like an app bar');
    });

    // sigmadev.digital, SSR-first, before the handover: the hero's link
    // labels showed through the consent banner on a phone and a desktop.
    // Every link was stacked above everything painted, so it stayed above a
    // banner pinned to the screen that the app paints over it.
    test('what is pinned over a link and painted after it covers it', () {
      const String doc = '<a href="/pricing" title="See pricing" aria-label="See pricing">See pricing</a>\n'
          '<h2>Cookies and measurement</h2>\n'
          '<a href="/privacy" title="Privacy policy" aria-label="Privacy policy">Privacy policy</a>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            // A page background pinned behind everything, painted first.
            _box(<num>[0, 0, 390, 800], '#ffffff', z: 0),
            _text('See pricing', <num>[40, 700, 100, 20], z: 5),
            // The banner, pinned to the bottom of the screen, over the link.
            _box(<num>[0, 600, 390, 200], '#fafafa', z: 10),
            _text('Cookies and measurement', <num>[16, 620, 300, 24], z: 11, scrolls: false),
            _text('Privacy policy', <num>[16, 760, 120, 20], z: 12, scrolls: false),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/pricing', 'name': 'See pricing', 'r': <num>[20, 690, 140, 40]},
            <String, Object?>{'k': 'a', 'href': '/privacy', 'name': 'Privacy policy', 'r': <num>[16, 755, 140, 30], 's': false},
          ]),
        ]),
      );
      int zOf(String id) {
        final RegExpMatch? found = RegExp('#$id\\{[^}]*z-index:(\\d+)').firstMatch(out);
        expect(found, isNotNull, reason: 'no z-index for #$id in $out');
        return int.parse(found!.group(1)!);
      }

      final String heroLink = RegExp(r'<a id="(dva\d+)" href="/pricing"').firstMatch(out)!.group(1)!;
      final String bannerLink = RegExp(r'<a id="(dva\d+)" href="/privacy"').firstMatch(out)!.group(1)!;
      final String heading = RegExp(r'<span id="(dvr\d+)">Cookies and measurement').firstMatch(out)!.group(1)!;
      final List<String> boxes = <String>[
        for (final RegExpMatch m in RegExp(r'#(dvp\d+)\{[^}]*background-color:(#[0-9a-f]+)').allMatches(out))
          if (m.group(2) == '#fafafa') m.group(1)!,
      ];
      final List<String> backgrounds = <String>[
        for (final RegExpMatch m in RegExp(r'#(dvp\d+)\{[^}]*background-color:(#[0-9a-f]+)').allMatches(out))
          if (m.group(2) == '#ffffff') m.group(1)!,
      ];
      expect(boxes, isNotEmpty, reason: out);
      expect(zOf(boxes.first), greaterThan(zOf(heroLink)), reason: 'the banner covers the link under it');
      expect(zOf(heading), greaterThan(zOf(heroLink)));
      expect(zOf(bannerLink), greaterThan(zOf(boxes.first)), reason: "the banner's own link is on the banner");
      expect(zOf(backgrounds.first), lessThan(zOf(heroLink)), reason: 'a pinned background stays behind');
    });

    // The same page, in a browser (sigmadev.digital, 16 Dec 2026): the banner
    // is painted over the hero's "Chat on WhatsApp", but its surface was a
    // layer piece with pointer-events:none, so a press on the blank part of
    // the banner went through to the link hidden under it, which the app
    // never lets happen. A surface pinned over the page's links takes the
    // press; a pinned background behind them does not.
    test('a surface pinned over a link takes the press, a background behind it does not', () {
      const String doc = '<a href="/pricing" title="See pricing" aria-label="See pricing">See pricing</a>\n'
          '<h2>Cookies and measurement</h2>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _box(<num>[0, 0, 390, 800], '#ffffff', z: 0),
            _text('See pricing', <num>[40, 700, 100, 20], z: 5),
            _box(<num>[0, 600, 390, 200], '#fafafa', z: 10),
            _text('Cookies and measurement', <num>[16, 620, 300, 24], z: 11, scrolls: false),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/pricing', 'name': 'See pricing', 'r': <num>[20, 690, 140, 40]},
          ]),
        ]),
      );
      String ruleOf(String colour) {
        final RegExpMatch? found = RegExp('#(dvp\\d+)\\{[^}]*background-color:$colour').firstMatch(out);
        expect(found, isNotNull, reason: 'no box in $colour in $out');
        return RegExp('#${found!.group(1)!}\\{[^}]*\\}').firstMatch(out)!.group(0)!;
      }

      expect(ruleOf('#fafafa'), contains('pointer-events:auto'), reason: 'the banner takes the press');
      expect(ruleOf('#ffffff'), isNot(contains('pointer-events')), reason: 'a background behind the links stays click-through');
      expect(RegExp(r'<a id="dva\d+" href="/pricing"[^>]*>').hasMatch(out), isTrue);
    });

    // ChopDesk's sign-in, SSR-first (Dartvel 3.50.9): the eye the app paints
    // (a MaterialIcons glyph, drawn by the layer) sat under the document's
    // reveal button, which kept the browser's own chrome -- a grey fill and
    // a border -- with its words hidden for the eye. A grey empty square
    // stood where the app draws the eye until Flutter took over.
    test('a password field\'s eye shows the app\'s eye, not an empty button over it', () {
      final String doc = '${dvDocumentField(type: 'password', label: 'Password', id: 'dv-field-1')}\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Password', <num>[20, 80, 200, 20], z: 1),
            _box(<num>[20, 100, 350, 50], '#ffffff', z: 2, scrolls: true),
            // visibility_outlined, where the app paints it.
            _text('\u{e8f4}', <num>[330, 113, 24, 24], z: 4, family: 'MaterialIcons', colour: '#49454f'),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'f', 'name': 'Password', 'r': <num>[20, 100, 350, 50]},
            <String, Object?>{'k': 'r', 'r': <num>[322, 105, 40, 40]},
          ]),
        ]),
      );
      final RegExpMatch button = RegExp(r'<button id="(dva\d+)"[^>]*class="dv-reveal"[^>]*>').firstMatch(out) ??
          (throw TestFailure('no reveal button in $out'));
      expect(button.group(0), contains('aria-label="Show password"'), reason: 'its name is unchanged');
      expect(button.group(0), contains('title="Show password"'));
      // It works before the app has loaded through the document's one script
      // (data-dv-reveal), never an inline handler the page's policy refuses.
      expect(button.group(0), contains('data-dv-reveal'), reason: 'it still works before the app has loaded');
      expect(button.group(0), isNot(contains('onclick=')), reason: 'an inline handler is refused by the page policy');
      expect(button.group(0), isNot(contains('tabindex="-1"')), reason: 'still a Tab stop');
      expect(RegExp('#${button.group(1)}\\{[^}]*left:322px[^}]*top:105px').hasMatch(out), isTrue,
          reason: 'placed where the app draws its eye, to be pressed there');
      expect(out, contains('content:"\\e8f4 "'), reason: 'the app\'s own eye is drawn by the layer');
      final RegExpMatch chrome = RegExp(r'\.dvl \.dv-reveal\{([^}]*)\}').firstMatch(out) ??
          (throw TestFailure('nothing takes the browser\'s chrome off the button over the eye in $out'));
      expect(chrome.group(1), allOf(contains('background:transparent'), contains('border:0'),
          contains('padding:0'), contains('appearance:none')));
      final int gate = out.indexOf('@media screen and (scripting:enabled)');
      expect(gate, isNonNegative);
      expect(out.indexOf('.dvl .dv-reveal{'), greaterThan(gate),
          reason: 'only the laid-out page: the reading column without scripting keeps hiding the eye');
    });

    test('a page with no password field carries no eye rules', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[_text('Ship faster', <num>[20, 40, 300, 40])]),
        ]),
      );
      expect(out, isNot(contains('dv-reveal')));
    });

    // sigmadev.digital's tools, SSR-first: each field drew its box and stood
    // empty until Flutter took over, though the app starts it with a link.
    test('a field shows the text the app starts it with, in its style', () {
      const String doc = '<p><label for="dv-field-1">Link or text</label> '
          '<input id="dv-field-1" type="text" name="Link or text" data-dv-field="Link or text"></p>\n';
      Map<String, Object?> typed(String text, List<num> rect) => <String, Object?>{
            ..._text(text, rect, z: 4, size: 17, colour: '#123456'),
            'k': 'e',
          };
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Link or text', <num>[20, 80, 200, 20], z: 1),
            _box(<num>[20, 100, 350, 50], '#ffffff', z: 2, scrolls: true),
            typed('https://sigmadev.digital', <num>[36, 113, 318, 24]),
            // A field the document has no input for (a menu that picks a
            // value): its text is drawn.
            typed('QR code', <num>[36, 213, 280, 24]),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'f', 'name': 'Link or text', 'r': <num>[20, 100, 350, 50]},
            <String, Object?>{'k': 'f', 'name': '', 'r': <num>[20, 200, 350, 50]},
          ]),
        ]),
      );
      final String input = RegExp(r'<input[^>]*>').firstMatch(out)!.group(0)!;
      expect(input, contains('value="https://sigmadev.digital"'));
      final RegExpMatch style = RegExp(r'#dv-field-1\{[^}]*font:[^}]*\}').firstMatch(out) ??
          (throw TestFailure('no style for the field in $out'));
      expect(style.group(0), contains('17px'));
      expect(style.group(0), contains('color:#123456'));
      expect(style.group(0), contains('padding:0 16px 0 16px'), reason: 'the text starts where the app starts it');
      expect(_visibleText(out), isNot(contains('https://sigmadev.digital')),
          reason: 'a value, not text the document says twice');
      expect(out, contains('content:"QR code"'), reason: 'drawn, where the document has no input');
    });

    // sigmadev.digital's keyword density checker, live on Dartvel 3.47.9: the
    // "Your content" box was painted where the app draws it, but the
    // document's own textarea was never placed there -- it stayed in the
    // reading column under the painted layer -- so a tap on the box hit the
    // painting and typing went nowhere until Flutter took over (8-15 s on a
    // phone). Every field is the document's own input, over its box.
    test('a field is placed over its painted box, so a tap types into it', () {
      const String doc = '<p><label for="dv-field-1">Your content</label> '
          '<textarea id="dv-field-1" name="Your content" data-dv-field="Your content"></textarea></p>\n'
          '<p><label for="dv-field-2">Phrase length</label> '
          '<input value="1" id="dv-field-2" type="text" name="Phrase length" data-dv-field="Phrase length"></p>\n';
      Map<String, Object?> editable(String text, List<num> rect, {bool oneLine = true}) => <String, Object?>{
            ..._text(text, rect, z: 4, size: 16, colour: '#0a0a0a'),
            'k': 'e',
            if (!oneLine) 'nw': null,
          };
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Your content', <num>[20, 480, 200, 20], z: 1),
            _box(<num>[20, 504, 350, 260], '#ffffff', z: 2, scrolls: true),
            editable('', <num>[40, 520, 310, 228], oneLine: false),
            _text('Phrase length', <num>[20, 790, 200, 20], z: 1),
            _box(<num>[20, 814, 350, 50], '#ffffff', z: 2, scrolls: true),
            editable('1', <num>[40, 827, 310, 24]),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'f', 'name': 'Your content', 'r': <num>[20, 504, 350, 260]},
            <String, Object?>{'k': 'f', 'name': 'Phrase length', 'r': <num>[20, 814, 350, 50]},
          ]),
        ]),
      );
      for (final (String id, String box) in <(String, String)>[
        ('dv-field-1', 'left:20px;top:504px;width:350px;height:260px'),
        ('dv-field-2', 'left:20px;top:814px;width:350px;height:50px'),
      ]) {
        final RegExpMatch placed = RegExp('#$id\\{left:[^}]*\\}').firstMatch(out) ??
            (throw TestFailure('$id is never placed: $out'));
        expect(placed.group(0), contains(box));
        expect(placed.group(0), contains('position:absolute'));
        expect(placed.group(0), contains('z-index:'), reason: 'above what is painted, so the tap is its own');
      }
      // An empty field has the style typing takes: the app's font, where the
      // app starts its text, top and side.
      final String style = RegExp(r'#dv-field-1\{[^}]*font:[^}]*\}').firstMatch(out)?.group(0) ??
          (throw TestFailure('no style for the empty field in $out'));
      expect(style, contains('16px'));
      expect(style, contains('color:#0a0a0a'));
      expect(style, contains('padding:16px 20px 16px 20px'), reason: 'text starts where the app starts it');
      expect(out, contains('<label for="dv-field-1">'), reason: 'the label still names it');
    });

    test("a textarea starts with the app's text, as its content", () {
      const String doc = '<p><label for="dv-field-1">Rows</label> '
          '<textarea id="dv-field-1" name="Rows" data-dv-field="Rows"></textarea></p>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            <String, Object?>{..._text('a,b\n1,2', <num>[36, 113, 318, 48], z: 4), 'k': 'e', 'nw': null},
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'f', 'name': 'Rows', 'r': <num>[20, 100, 350, 80]},
          ]),
        ]),
      );
      expect(out, contains('data-dv-field="Rows">a,b\n1,2</textarea>'));
      expect(out, isNot(contains('content:"a,b')), reason: 'in the field, not drawn over it');
    });

    test("an empty field's hint is its placeholder, gone when the visitor types", () {
      const String doc = '<p><label for="dv-field-1">Link</label> '
          '<input id="dv-field-1" type="text" name="Link" data-dv-field="Link"></p>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _box(<num>[20, 100, 350, 50], '#ffffff', z: 2, scrolls: true),
            <String, Object?>{..._text('', <num>[36, 113, 318, 24], z: 4), 'k': 'e'},
            _text('https://example.com', <num>[36, 113, 200, 24], z: 4, colour: '#888888'),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'f', 'name': 'Link', 'r': <num>[20, 100, 350, 50]},
          ]),
        ]),
      );
      final String input = RegExp(r'<input[^>]*>').firstMatch(out)!.group(0)!;
      expect(input, contains('placeholder="https://example.com"'));
      expect(out, isNot(contains('content:"https://example.com"')),
          reason: 'drawn over the field, it stays on top of what is typed');
      expect(out, contains('#dv-field-1::placeholder{color:#888888'));
    });

    // sigmadev.digital's keyword density checker: an icon glyph painted at
    // the end of an empty field was taken for its hint -- an empty-looking
    // placeholder, and the icon gone from the page.
    test("an icon in an empty field is drawn, never taken for the field's hint", () {
      const String doc = '<p><label for="dv-field-1">Rows</label> '
          '<textarea id="dv-field-1" name="Rows" data-dv-field="Rows"></textarea></p>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            <String, Object?>{..._text('', <num>[36, 113, 318, 228], z: 4), 'k': 'e', 'nw': null},
            _text('\u{e5cd}', <num>[312, 300, 20, 20], z: 5, family: 'MaterialIcons'),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'f', 'name': 'Rows', 'r': <num>[20, 100, 350, 260]},
          ]),
        ]),
      );
      expect(out, isNot(contains('placeholder=')));
      expect(out, contains(r'content:"\e5cd "'), reason: 'the icon is still drawn');
    });

    test('a button is a Tab stop before the app is there', () {
      const String doc = '<p><strong role="button" title="Analyse" aria-label="Analyse">Analyse</strong></p>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Analyse', <num>[30, 110, 80, 24], z: 3),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'b', 'name': 'Analyse', 'r': <num>[20, 100, 100, 44]},
          ]),
        ]),
      );
      expect(RegExp(r'<strong [^>]*tabindex="0"').hasMatch(out), isTrue, reason: out);
    });

    test('a password field is never given a value', () {
      const String doc = '<p><label for="dv-field-1">Password</label> '
          '<input id="dv-field-1" type="password" name="Password" data-dv-field="Password"></p>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            <String, Object?>{..._text('secret', <num>[36, 113, 318, 24], z: 4), 'k': 'e'},
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'f', 'name': 'Password', 'r': <num>[20, 100, 350, 50]},
          ]),
        ]),
      );
      expect(out, isNot(contains('secret')));
    });

    test('dark colours come from the dark capture', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _box(<num>[0, 0, 390, 800], '#ffffff'),
            _text('Ship faster', <num>[20, 100, 350, 40], z: 1, colour: '#111111'),
          ], dark: <Map<String, Object?>>[
            _box(<num>[0, 0, 390, 800], '#000000'),
            _text('Ship faster', <num>[20, 100, 350, 40], z: 1, colour: '#eeeeee'),
          ]),
        ]),
      );
      final String dark = out.substring(out.indexOf('@media (prefers-color-scheme:dark){'));
      expect(dark, contains('color:#eeeeee'));
      expect(dark, contains('background-color:#000000'));
    });

    test('only on a screen, with scripting, before the handover', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[_text('Ship faster', <num>[20, 100, 350, 40])]),
        ]),
      );
      final String style = RegExp(r'<style class="dvl-style">(.*?)</style>', dotAll: true).firstMatch(out)!.group(1)!;
      // Not for a visitor whose accessibility settings ask for large text or
      // high contrast (data-dv-plain): the layout is the default settings'.
      final int gate = style.indexOf('@media screen and (scripting:enabled){html:not([data-dv-app]):not([data-dv-plain]){');
      expect(gate, greaterThanOrEqualTo(0));
      // The layer is hidden outside the gate: print, scripting off, after the
      // handover, and a browser that cannot read the nested rules.
      expect(style.indexOf('.dvl .dvp{display:none}'), lessThan(gate));
      expect(style.indexOf('#dvr'), greaterThan(gate));
    });

    test('the app\'s own fonts, by the family names it painted with', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Ship faster', <num>[20, 100, 350, 40], family: 'Inter', weight: 700),
            _text('Build once.', <num>[20, 150, 200, 24], family: null),
          ]),
        ]),
        fonts: <String, List<DVLayoutFont>>{
          'Inter': <DVLayoutFont>[const DVLayoutFont('assets/fonts/inter.abc.woff2')],
          'Roboto': <DVLayoutFont>[const DVLayoutFont('assets/fonts/roboto.def.woff2', weight: 400)],
          'Unused': <DVLayoutFont>[const DVLayoutFont('assets/fonts/unused.woff2')],
        },
      );
      expect(out, contains('@font-face{font-family:"Inter";src:url(assets/fonts/inter.abc.woff2);'
          'font-weight:1 1000;font-style:normal;font-display:swap}'));
      expect(out, contains('@font-face{font-family:"Roboto";src:url(assets/fonts/roboto.def.woff2);'
          'font-weight:400;font-style:normal;font-display:swap}'));
      expect(out, isNot(contains('unused.woff2')));
      // No family: the engine's default, Roboto.
      expect(RegExp(r'font:400 16px/24px "Roboto"').hasMatch(out), isTrue);
    });

    test('an icon font is blocked until it loads, not swapped: no missing-glyph boxes in the first paint', () {
      // dartvel.dev's first paint on a phone drew its menu and scroll icons
      // as boxes: an icon is a private-use character in MaterialIcons, and
      // with font-display:swap the browser shows the fallback's missing-glyph
      // box until the icon font arrives. Text keeps swap (readable at once).
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Ship faster', <num>[20, 100, 350, 40], family: 'Inter'),
            _text('', <num>[340, 16, 24, 24], family: 'MaterialIcons', z: 3, scrolls: false),
          ]),
        ]),
        fonts: <String, List<DVLayoutFont>>{
          'Inter': <DVLayoutFont>[const DVLayoutFont('assets/fonts/inter.woff2')],
          'MaterialIcons': <DVLayoutFont>[const DVLayoutFont('fonts/MaterialIcons-Regular.otf')],
        },
      );
      expect(out, contains('@font-face{font-family:"MaterialIcons";src:url(fonts/MaterialIcons-Regular.otf);'
          'font-weight:1 1000;font-style:normal;font-display:block}'));
      expect(out, contains('@font-face{font-family:"Inter";src:url(assets/fonts/inter.woff2);'
          'font-weight:1 1000;font-style:normal;font-display:swap}'));
    });

    test('a fallback family the app does not bundle is not named: the app cannot draw with it', () {
      // Flutter on the web draws only with the fonts the app bundles (and its
      // own fallbacks), never the visitor's system fonts. The capture's
      // theme still lists the capture host's platform fallbacks (Material's
      // Linux list on a Linux build box); named in the stylesheet, each one
      // missing cost the browser a font lookup before the first paint, and
      // one present drew in a font the app never shows.
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Ship faster', <num>[20, 100, 350, 40], runs: <Map<String, Object?>>[
              <String, Object?>{
                't': 'Ship faster',
                'f': 'Inter',
                'fs': 16,
                'fw': 700,
                'c': '#111111',
                'ff': <String>['Ubuntu', 'Adwaita Sans', 'NotoEmoji', 'Cantarell'],
              },
            ]),
          ]),
        ]),
        fonts: <String, List<DVLayoutFont>>{
          'Inter': <DVLayoutFont>[const DVLayoutFont('assets/fonts/inter.abc.woff2')],
          'NotoEmoji': <DVLayoutFont>[const DVLayoutFont('assets/fonts/emoji.abc.woff2')],
        },
      );
      expect(out, contains('font:700 16px/24px "Inter","NotoEmoji",sans-serif'), reason: out);
      for (final String missing in <String>['Ubuntu', 'Adwaita Sans', 'Cantarell']) {
        expect(out, isNot(contains(missing)));
      }
      expect(out, contains('@font-face{font-family:"NotoEmoji"'));
    });

    test('the end of the first screen is marked, before the stylesheet for below the fold', () {
      // The head holds the first paint until this element is parsed
      // (dvSsrFirstHead), so the first frame is the first screen in place:
      // never the bare canvas, never half of it.
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Ship faster', <num>[20, 100, 350, 40]),
            _text('See pricing', <num>[20, 5000, 100, 20]),
          ]),
        ]),
      );
      const String marker = '<i id="$dvFirstScreenId" aria-hidden="true" hidden></i>';
      expect(marker.allMatches(out), hasLength(1), reason: out);
      final List<RegExpMatch> styles =
          RegExp(r'<style class="dvl-style">(.*?)</style>', dotAll: true).allMatches(out).toList();
      expect(out.indexOf(marker), greaterThan(out.indexOf('See pricing')));
      expect(out.indexOf(marker), lessThan(out.indexOf(styles.last.group(0)!)));
      // Find skips it like the rest of the layout's own pieces.
      expect(dvFindableHtml(out), contains(marker));
      expect(dvFindableHtml(out), isNot(contains('<section hidden="until-found" data-dv-anchor="3"><i id')));
    });

    test('everything above the fold: the marker still ends the document', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[_text('Ship faster', <num>[20, 100, 350, 40])]),
        ]),
      );
      expect(out, endsWith('<i id="$dvFirstScreenId" aria-hidden="true" hidden></i></div>'));
    });

    test('a slot keeps the shape the server fills on each request', () {
      const String slotted = '<p><span data-dv-slot="today">Monday</span></p>\n';
      final String out = dvSsrFirstLayout(
        slotted,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[_text('Monday', <num>[20, 100, 100, 24])]),
        ]),
      );
      expect(RegExp(r'<span id="dvr\d+"><span data-dv-slot="today">Monday</span></span>').hasMatch(out), isTrue,
          reason: out);
      expect(dvFillPageSlots(out, <String, String>{'today': 'Tuesday'}), contains('>Tuesday</span>'));
    });

    test('painted text cannot close the style element', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[_text('</style><script>x()</script>', <num>[0, 0, 10, 10])]),
        ]),
      );
      expect(out, isNot(contains('</style><script>')));
    });

    test('the stylesheet means the same after the page minifier', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(400, <Map<String, Object?>>[
            _box(<num>[0, 0, 400, 800], '#ffffff'),
            _text('Ship faster', <num>[50, 100, 300, 40], z: 1),
            _text('\u{e5d2}', <num>[350, 10, 24, 24], z: 2, family: 'MaterialIcons'),
          ]),
          _width(1000, <Map<String, Object?>>[_text('Ship faster', <num>[350, 100, 300, 40], z: 1)]),
        ]),
      );
      String style(String html) =>
          RegExp(r'<style class="dvl-style">(.*?)</style>', dotAll: true).firstMatch(html)!.group(1)!;
      // The minifier reads nested rules as declarations; nothing written may
      // depend on a space it would take out.
      expect(dvMinifyCss(style(out)), style(out));
    });

    test('a run filled with a gradient is real text clipped to its gradient', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Ship faster', <num>[20, 100, 350, 40], runs: <Map<String, Object?>>[
              <String, Object?>{'t': 'Ship ', 'f': 'Inter', 'fs': 32, 'fw': 700, 'c': '#ffffff'},
              <String, Object?>{
                't': 'faster',
                'f': 'Inter',
                'fs': 32,
                'fw': 700,
                'c': '#ffffff',
                'g': 'linear-gradient(120deg,#ffffff 0%,#a3a3a3 100%)',
              },
            ]),
          ]),
        ]),
      );
      expect(out, contains('<h1><span id="dvr'));
      expect(_visibleText(out), _visibleText(_doc));
      final String sub = RegExp(r'<span id="(dvr[\d-]+)">faster</span>').firstMatch(out)!.group(1)!;
      final RegExp rule = RegExp('#$sub[^{]*\\{([^}]*)\\}');
      final String style = rule.firstMatch(out)!.group(1)!;
      expect(style, contains('background-image:linear-gradient(120deg,#ffffff 0%,#a3a3a3 100%)'));
      expect(style, contains('-webkit-background-clip:text'));
      expect(style, contains('-webkit-text-fill-color:transparent'));
      // Selected, the glyphs show again.
      expect(out, contains('::selection{-webkit-text-fill-color:'));
    });

    test('a section the height of the screen grows with the screen', () {
      // Captured at 800 and 1000 high: the hero is the screen's height, the
      // headline sits in its middle and the next section starts below it.
      Map<String, Object?> at(num height) => <String, Object?>{
            'height': height,
            'items': <Map<String, Object?>>[
              <String, Object?>{'k': 'b', 'r': <num>[0, 0, 390, height], 'z': 0, 's': true, 'bg': '#000000'},
              _text('Ship faster', <num>[20, height / 2 - 20, 350, 40], z: 1),
              _text('Build once.', <num>[20, height + 40, 200, 24], z: 2),
            ],
            'controls': <Object?>[],
          };
      final Map<String, Object?> width = _width(390, (at(800)['items']! as List<Object?>).cast())
        ..['tall'] = at(1000);
      final String out = dvSsrFirstLayout(_doc, _capture(<Map<String, Object?>>[width]));
      String id(String text) => RegExp('<span id="(dvr\\d+)">$text').firstMatch(out)!.group(1)!;
      expect(out, contains('#${id('Ship faster')}{left:20px;top:calc(-20px + 50dvh);'));
      expect(out, contains('#${id('Build once.')}{left:20px;top:calc(40px + 100dvh);'));
      final String hero = RegExp(r'<i id="(dvp\d+)">').firstMatch(out)!.group(1)!;
      expect(out, contains('#$hero{left:0px;top:0px;width:390px;height:100dvh'));
      expect(out, contains('.dvl{height:calc(64px + 100dvh)}'));
      // What does not depend on the height is written as before.
      expect(out, contains('left:20px;top:calc(-20px + 50dvh);width:350px;height:40px'));
    });

    test('widths captured at different heights: the height is not read as width', () {
      // 360 is captured 800 high and 390 844 high; the page is the screen's
      // height at both, which is no change with width at all.
      Map<String, Object?> at(int width, num height) {
        List<Map<String, Object?>> items(num h) => <Map<String, Object?>>[
              <String, Object?>{'k': 'b', 'r': <num>[0, 0, width, h], 'z': 0, 's': false, 'bg': '#000000'},
              _text('Ship faster', <num>[20, h - 60, 300, 40], z: 1, scrolls: false),
            ];
        return <String, Object?>{
          'width': width,
          'height': height,
          'light': <String, Object?>{'width': width, 'height': height, 'items': items(height)},
          'controls': <Object?>[],
          'tall': <String, Object?>{'height': height * 1.25, 'items': items(height * 1.25), 'controls': <Object?>[]},
        };
      }

      final String out = dvSsrFirstLayout(_doc, _capture(<Map<String, Object?>>[at(360, 800), at(390, 844)]));
      final String hero = RegExp(r'<i id="(dvp\d+)">').firstMatch(out)!.group(1)!;
      final String id = RegExp(r'<span id="(dvr\d+)">Ship faster').firstMatch(out)!.group(1)!;
      expect(out, isNot(contains('146.67vw')));
      expect(out, contains('#$hero{left:0px;top:0px;width:calc(0px + 100vw);height:100dvh'));
      expect(out, contains('#$id{left:20px;top:calc(-60px + 100dvh);width:300px;height:40px'));
    });

    test('what is not paired at the second height still counts in the scroll height', () {
      // The footer at 3000 is not found at the taller screen (a lazy list
      // built differently): the scroll height must not shrink with the screen.
      final Map<String, Object?> width = _width(390, <Map<String, Object?>>[
        _text('Ship faster', <num>[20, 100, 350, 40]),
        <String, Object?>{'k': 'b', 'r': <num>[0, 2900, 390, 100], 'z': 2, 's': true, 'bg': '#222222'},
      ])
        ..['tall'] = <String, Object?>{
          'height': 1000,
          'items': <Map<String, Object?>>[_text('Ship faster', <num>[20, 100, 350, 40])],
          'controls': <Object?>[],
        };
      final String out = dvSsrFirstLayout(_doc, _capture(<Map<String, Object?>>[width]));
      expect(out, contains('.dvl{height:3000px}'));
    });

    // dartvel.dev before the handover (found fixing PR #523): the header the
    // app keeps fixed scrolled away with the document, and a bottom bar
    // would too. The app scrolls only the page area between them, which the
    // capture reports as `pg`. Outside it nothing scrolls in the app, and
    // the page area clips what scrolls, so nothing that scrolls is ever
    // drawn over the header or the bar, whatever their paint order.
    test('a header and a bar outside the region the app scrolls stay fixed, over the page', () {
      const String doc = '<header><p>Dartvel</p></header>\n<h1>Row 0</h1>\n<p>Row 29</p>\n<nav><p>Bottom bar</p></nav>\n';
      Map<String, Object?> snapshot(num height) => <String, Object?>{
            'width': 390,
            'height': height,
            'pg': <num>[0, 60, 390, height - 116],
            'items': <Map<String, Object?>>[
              // The page background, pinned behind everything.
              _box(<num>[0, 0, 390, height], '#fafafa', z: 0),
              // The header, painted before the page (a Column paints in order).
              _box(<num>[0, 0, 390, 60], '#101010', z: 1),
              _text('Dartvel', <num>[16, 18, 100, 24], z: 2, scrolls: false),
              _text('Row 0', <num>[16, 80, 200, 24], z: 3),
              _text('Row 29', <num>[16, 1500, 200, 24], z: 4),
              _box(<num>[0, height - 56, 390, 56], '#202020', z: 5),
              _text('Bottom bar', <num>[16, height - 40, 120, 24], z: 6, scrolls: false),
            ],
          };
      final Map<String, Object?> width = <String, Object?>{
        'width': 390,
        'height': 800,
        'light': snapshot(800),
        'controls': <Object?>[],
      };
      final String out = dvSsrFirstLayout(doc, _capture(<Map<String, Object?>>[width]));
      String rule(String id) => RegExp('#$id\\{[^}]*\\}').firstMatch(out)!.group(0)!;
      int zOf(String id) => int.parse(RegExp(r'z-index:(\d+)').firstMatch(rule(id))?.group(1) ?? '0');
      String box(String colour) =>
          RegExp('#(dvp\\d+)\\{[^}]*background-color:$colour').firstMatch(out)!.group(1)!;
      String run(String text) => RegExp('<span id="(dvr\\d+)">$text<').firstMatch(out)!.group(1)!;

      for (final String pinned in <String>[box('#101010'), run('Dartvel'), box('#202020'), run('Bottom bar')]) {
        expect(rule(pinned), contains('position:fixed'), reason: '$pinned stays put: ${rule(pinned)}');
        expect(zOf(pinned), greaterThan(zOf(run('Row 0'))), reason: 'the page scrolls under $pinned, never over it');
        expect(zOf(pinned), greaterThan(zOf(run('Row 29'))));
      }
      expect(zOf(run('Dartvel')), greaterThan(zOf(box('#101010'))), reason: "the header's words stay on the header");
      expect(rule(run('Row 0')), isNot(contains('position:fixed')));
      expect(zOf(box('#fafafa')), lessThan(zOf(run('Row 0'))), reason: 'a background behind the page stays behind');
      // In the app the page area clips the page, so behind a translucent
      // header (sigmadev.digital's is 96% white) or a header with no surface
      // of its own there is only the background, never a scrolled row. The
      // background is drawn again over the bands outside the region, under
      // the header and the bar and over the page.
      final List<String> bands = <String>[
        for (final RegExpMatch match
            in RegExp(r'((?:#dvp\d+,)*#dvp\d+)\{[^}]*background-color:#fafafa').allMatches(out))
          for (final String id in match.group(1)!.split(',').map((String id) => id.substring(1)))
            if (RegExp('#$id\\{[^}]*position:fixed').hasMatch(out) && zOf(id) > zOf(run('Row 29'))) id,
      ];
      expect(bands.map((String id) => RegExp(r'top:([\d.]+)px;width:[^;]+;height:([\d.]+)px').firstMatch(rule(id))?.group(0)),
          unorderedEquals(<String>['top:0px;width:390px;height:60px', 'top:744px;width:390px;height:56px']),
          reason: out);
      for (final String band in bands) {
        expect(zOf(band), lessThan(zOf(box('#101010'))), reason: 'the header is drawn over the band');
      }
      // The document ends where the app's scroll ends: the last row above the
      // bar, not under it.
      expect(out, contains('.dvl{height:1580px}'));
      // An anchor, a find match or a focused link is scrolled clear of them.
      expect(out, contains('.dv-fallback:has(>.dvl){scroll-padding:60px 0 56px}'));
    });

    test('a capture that names no scrolling region keeps its pinned pieces in paint order', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _box(<num>[0, 0, 390, 60], '#101010', z: 1),
            _text('Ship faster', <num>[16, 80, 200, 24], z: 3),
          ]),
        ]),
      );
      expect(out, isNot(contains('scroll-padding')));
      expect(out, contains('.dvl{height:800px}'));
    });

    test('a capture with no second height is laid out as before', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[_text('Ship faster', <num>[20, 100, 350, 40])]),
        ]),
      );
      expect(out, isNot(contains('dvh')));
    });

    test('a link kept only for readers shows itself when the keyboard reaches it', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[_text('Ship faster', <num>[20, 100, 350, 40])]),
        ]),
      );
      // "See pricing" is not painted: kept for readers, hidden from the eye,
      // and no Tab stop is ever invisible.
      expect(out, contains('<span class="dvu">See pricing</span>'));
      expect(out, contains('.dvu:focus-within'));
      expect(out, matches(RegExp(r'\.dvl \.dvu:focus-within[,{][^}]*clip-path:none')));
      // A link whose own text is kept only for readers shows itself too.
      expect(out, matches(RegExp(r'<a [^>]*class="dvf"[^>]*href="/pricing"|<a [^>]*href="/pricing"[^>]*class="dvf"')));
      expect(out, matches(RegExp(r'\.dvl \.dvf:focus[,{][^}]*clip-path:none')));
    });

    test('a placed link with nothing but a picture in it keeps its place when focused', () {
      final String out = dvSsrFirstLayout(
        '<a href="/" aria-label="Home"><img src="logo.png" alt=""></a>\n',
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            <String, Object?>{'k': 'i', 'r': <num>[20, 16, 80, 40], 'z': 1, 's': false, 'src': 'logo.png', 'fit': 'contain'},
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/', 'name': 'Home', 'r': <num>[20, 16, 80, 40]},
          ]),
        ]),
      );
      expect(out, isNot(contains('class="dvf"')));
    });

    // A sentence with links in it (DVWidgetSpan) is one <p> with its links
    // inline. The app paints its words as one paragraph with a gap for each
    // link (placeholders, not in the paragraph's text) and each link's words
    // as a paragraph of their own in that gap. Each piece was placed on its
    // own: the paragraph's words drawn by the layer, the document's words
    // hidden, and the links at their boxes on top, so the page showed "Our ,
    // and explain" with the links floating over it, and find and a selection
    // stopped at every link (sigmadev.digital/about, Dartvel 3.47.8).
    const String sentence = '<p>Questions, or a project in mind? '
        '<a href="/contact" title="Get a free quote" aria-label="Get a free quote">Get a free quote</a>. Our '
        '<a href="/privacy" title="privacy policy" aria-label="privacy policy">privacy policy</a> '
        'explain how we handle your data.</p>\n';
    Map<String, Object?> sentenceWidth(int width, List<num> rect, List<num> quote, List<num> privacy) =>
        _width(width, <Map<String, Object?>>[
          _text('Questions, or a project in mind? . Our  explain how we handle your data.', rect, z: 3, runs:
              <Map<String, Object?>>[
            <String, Object?>{'t': 'Questions, or a project in mind?', 'f': 'Inter', 'fs': 16, 'fw': 400, 'c': '#111111'},
            <String, Object?>{'t': ' ', 'f': 'Inter', 'fs': 16, 'fw': 400, 'c': '#111111'},
            <String, Object?>{'t': '. Our', 'f': 'Inter', 'fs': 16, 'fw': 400, 'c': '#111111'},
            <String, Object?>{'t': ' ', 'f': 'Inter', 'fs': 16, 'fw': 400, 'c': '#111111'},
            <String, Object?>{'t': ' ', 'f': 'Inter', 'fs': 16, 'fw': 400, 'c': '#111111'},
            <String, Object?>{'t': 'explain how we handle your data.', 'f': 'Inter', 'fs': 16, 'fw': 400, 'c': '#111111'},
          ])..['nw'] = false..['lines'] = 2,
          _text('Get a free quote', quote, z: 4, runs: <Map<String, Object?>>[
            <String, Object?>{'t': 'Get a free quote', 'f': 'Inter', 'fs': 16, 'fw': 400, 'c': '#1d4ed8', 'd': 'underline'},
          ]),
          _text('privacy policy', privacy, z: 5, runs: <Map<String, Object?>>[
            <String, Object?>{'t': 'privacy policy', 'f': 'Inter', 'fs': 16, 'fw': 400, 'c': '#1d4ed8', 'd': 'underline'},
          ]),
        ], controls: <Map<String, Object?>>[
          <String, Object?>{'k': 'a', 'href': '/contact', 'name': 'Get a free quote', 'r': quote},
          <String, Object?>{'k': 'a', 'href': '/privacy', 'name': 'privacy policy', 'r': privacy},
        ]);

    test('a sentence with links is one text block, its links inline in it', () {
      final String out = dvSsrFirstLayout(
        sentence,
        _capture(<Map<String, Object?>>[
          sentenceWidth(390, <num>[20, 300, 350, 48], <num>[270, 300, 120, 24], <num>[60, 324, 100, 24]),
        ]),
      );
      // One run holds the whole sentence, words and links, as the document
      // reads it: nothing of it hidden, nothing of it drawn by the layer.
      final RegExpMatch block = RegExp(r'<p><span id="(dvr\d+)">(.*?)</span></p>', dotAll: true).firstMatch(out)!;
      final String id = block.group(1)!;
      final String inside = block.group(2)!;
      expect(_visibleText(inside), 'Questions, or a project in mind? Get a free quote. Our privacy policy explain how we handle your data.');
      expect(inside, isNot(contains('dvu')));
      expect(out, isNot(contains('content:"Questions')));
      // Placed at the paragraph's box, wrapping as the app wraps it.
      expect(out, contains('#$id{left:20px;top:300px;width:350px;height:48px'));
      expect(out, matches(RegExp('#$id[,{][^}]*white-space:pre-wrap')));
      // Each link flows in the line, styled in place: no box of its own.
      final List<RegExpMatch> links = RegExp(r'<a id="(dva\d+)" href="[^"]+"[^>]*><span id="(dvr\d+)">').allMatches(inside).toList();
      expect(links, hasLength(2));
      for (final RegExpMatch link in links) {
        expect(out, isNot(matches(RegExp('#${link.group(1)}\\{left:'))));
        expect(out, isNot(matches(RegExp('#${link.group(2)}\\{left:'))));
        expect(out, isNot(matches(RegExp('#${link.group(1)}\\{[^}]*position:absolute'))));
        expect(out, matches(RegExp('#${link.group(2)}[,{][^}]*text-decoration:underline')));
        expect(out, matches(RegExp('#${link.group(2)}[,{][^}]*color:#1d4ed8')));
      }
    });

    test('a sentence the app does not paint as one keeps its pieces as before', () {
      // Nothing painted matches the sentence's words: its text and links are
      // matched one by one, as any other.
      final String out = dvSsrFirstLayout(
        sentence,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Get a free quote', <num>[40, 300, 120, 24], z: 5),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/contact', 'name': 'Get a free quote', 'r': <num>[40, 300, 120, 24]},
          ]),
        ]),
      );
      expect(out, isNot(contains('<p><span id="dvr')));
      expect(out, matches(RegExp(r'#dva\d+\{left:40px;top:300px')));
    });


    // ChopDesk and EatingToday, 3.47.12: a link whose name is not the words it
    // paints ("Browse every recipe" painting "Recipes", "Set up your
    // restaurant today" painting "Set up your restaurant") had
    // only its name, hidden for readers, and the painted words drawn as
    // decoration: Ctrl+F found no link for the words on screen.
    test('a link painting other words than its name carries them as its own findable text', () {
      const String doc = '<a href="/recipes" title="Browse every recipe" aria-label="Browse every recipe">Browse every recipe</a>\n'
          '<h1>Nigerian recipes</h1>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Recipes', <num>[200, 20, 60, 20], z: 3),
            _text('Nigerian recipes', <num>[20, 100, 300, 40], z: 1),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/recipes', 'name': 'Browse every recipe', 'r': <num>[190, 10, 80, 40]},
          ]),
        ]),
      );
      final RegExpMatch? painted =
          RegExp(r'<a id="(dva\d+)"[^>]*>(?:(?!</a>).)*<span id="(dvr\d+)" class="dvo" aria-hidden="true">Recipes</span>')
              .firstMatch(out);
      expect(painted, isNotNull, reason: out);
      // Placed where the app paints it, relative to the link: 200 - 190, 20 - 10.
      expect(out, contains('#${painted!.group(2)}{left:10px;top:10px;width:60px;height:20px'));
      // Not drawn a second time by the layer.
      expect(out, isNot(contains('content:"Recipes"')));
      // The name is still what a screen reader hears, and the reading column
      // (print, no script, after the handover) does not show the words twice.
      expect(out, contains('aria-label="Browse every recipe"'));
      expect(out, contains('.dvl .dvo{display:none}'));
    });

    // Hotel room cards, 3.50.14: a card link whose name is some of what it
    // paints ("Standard Room, ₦35,000 a night") had those words as its text,
    // and the rest it paints (the room's summary, its beds and size) drawn as
    // decoration: not found by Ctrl+F, not selectable, and not in the page
    // the capture answers line up.
    test("a link painting more than its name carries the rest as its own findable text too", () {
      const String doc = '<a href="/room/standard" title="Standard Room, ₦35,000 a night" aria-label="Standard Room, ₦35,000 a night">'
          '<span>Standard Room</span>, <span>₦35,000 a night</span></a>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Standard Room', <num>[30, 210, 200, 24], z: 3),
            _text('A quiet room with a work desk.', <num>[30, 240, 300, 20], z: 3),
            _text('₦35,000 a night', <num>[30, 270, 200, 24], z: 3),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/room/standard', 'name': 'Standard Room, ₦35,000 a night', 'r': <num>[20, 10, 340, 300]},
          ]),
        ]),
      );
      expect(out, matches(RegExp(r'<a id="dva\d+"[^>]*>(?:(?!</a>).)*<span id="dvr\d+" class="dvo" aria-hidden="true">A quiet room with a work desk.</span>')), reason: out);
      expect(out, isNot(contains('content:"A quiet room')));
      expect(out, contains('aria-label="Standard Room, ₦35,000 a night"'));
    });

    // hotel-dv, 3.50.15: the first room card, cut by the bottom of a phone's
    // screen, reached as far down as it is tall at another width, and took
    // the next card's summary as its own words.
    test("a link takes only the painted words no other link's own box holds", () {
      const String doc = '<a href="/room/standard" title="Standard Room" aria-label="Standard Room"><span>Standard Room</span></a>\n'
          '<a href="/room/twin" title="Twin Room" aria-label="Twin Room"><span>Twin Room</span></a>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Standard Room', <num>[30, 610, 200, 24], z: 3),
            _text('A bright, simple room.', <num>[30, 640, 300, 20], z: 3),
            _text('Twin Room', <num>[30, 830, 200, 24], z: 3),
            _text('Two double beds.', <num>[30, 860, 300, 20], z: 3),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/room/standard', 'name': 'Standard Room', 'r': <num>[20, 600, 340, 200]},
            <String, Object?>{'k': 'a', 'href': '/room/twin', 'name': 'Twin Room', 'r': <num>[20, 820, 340, 100]},
          ]),
          _width(1024, <Map<String, Object?>>[
            _text('Standard Room', <num>[30, 410, 200, 24], z: 3),
            _text('A bright, simple room.', <num>[30, 440, 300, 20], z: 3),
            _text('Twin Room', <num>[400, 410, 200, 24], z: 3),
            _text('Two double beds.', <num>[400, 440, 300, 20], z: 3),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/room/standard', 'name': 'Standard Room', 'r': <num>[20, 400, 340, 300]},
            <String, Object?>{'k': 'a', 'href': '/room/twin', 'name': 'Twin Room', 'r': <num>[390, 400, 340, 300]},
          ]),
        ]),
      );
      final RegExp twin = RegExp(r'<a id="dva\d+" href="/room/twin"[^>]*>(?:(?!</a>).)*class="dvo" aria-hidden="true">Two double beds.</span>');
      expect(out, matches(twin), reason: out);
      final RegExp standard = RegExp(r'<a id="dva\d+" href="/room/standard"[^>]*>((?:(?!</a>).)*)</a>');
      expect(standard.firstMatch(out)!.group(1), isNot(contains('Two double beds')));
      expect(standard.firstMatch(out)!.group(1), contains('A bright, simple room.'));
    });

    test('painted icon glyphs inside a link stay drawn by the layer, not made its text', () {
      const String doc = '<a href="/menu" title="Open the menu" aria-label="Open the menu">Open the menu</a>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('\u{e5d2}', <num>[350, 10, 24, 24], z: 2, family: 'MaterialIcons'),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/menu', 'name': 'Open the menu', 'r': <num>[340, 0, 44, 44]},
          ]),
        ]),
      );
      expect(out, isNot(contains('class="dvo"')));
    });

    // ChopDesk /sign-in, 3.47.12: the header link "Sign in to your desk"
    // (painting "Sign in") came first in the document and took the page's
    // heading "Sign in to your desk", painted far from its box; the heading was
    // left without its text and the link held a heading-sized run in a
    // header-sized box.
    test("a link takes only words painted in its own box, never a heading's elsewhere", () {
      const String doc = '<a href="/sign-in" title="Sign in to your desk" aria-label="Sign in to your desk">Sign in to your desk</a>\n'
          '<h1>Sign in to your desk</h1>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Sign in', <num>[300, 20, 60, 20], z: 3),
            _text('Sign in to your desk', <num>[20, 100, 340, 40], z: 1),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/sign-in', 'name': 'Sign in to your desk', 'r': <num>[290, 10, 80, 40]},
          ]),
        ]),
      );
      final String heading = RegExp(r'<h1><span id="(dvr\d+)">Sign in to your desk</span></h1>').firstMatch(out)?.group(1) ?? '';
      expect(heading, isNotEmpty, reason: out);
      expect(out, contains('#$heading{left:20px;top:100px'));
      final RegExpMatch link = RegExp(r'<a id="dva\d+"[^>]*><span id="(dvr\d+)">Sign in</span> <span class="dvu">to your desk</span></a>').firstMatch(out)!;
      expect(out, contains('#${link.group(1)}{left:10px;top:10px'));
    });

    // EatingToday /recipes at 1024: the semantics host clips a card's box to
    // the screen, so a title painted across the bottom edge has its centre
    // outside its link's box. It is still the link's own text.
    test("a link's box cut by the screen edge still takes the words painted across it", () {
      const String doc = '<a href="/recipes/jollof" title="Recipe for Jollof" aria-label="Recipe for Jollof">Recipe for Jollof</a>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(1024, <Map<String, Object?>>[
            _text('Jollof', <num>[69, 755, 422, 54], z: 3),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/recipes/jollof', 'name': 'Recipe for Jollof', 'r': <num>[50, 735, 460, 33]},
          ]),
        ]),
      );
      expect(out, matches(RegExp(r'<span id="dvr\d+">Jollof</span>')), reason: out);
      expect(out, isNot(contains('content:"Jollof"')));
    });

    // sigmadev.digital /pricing-plans-and-services, 3.47.14 to 3.47.16: a row
    // of category links near the fold whose names are also section headings
    // further down. At 360 and 390 the semantics host clipped the links' boxes
    // to the screen's bottom edge (a 3 px sliver, the painted words wholly
    // below it), so the words were not in the box: the heading, earlier in
    // the matching, took the link's painted words, the link was left with no
    // text and no box, and the heading's own words were drawn as decoration.
    test('a link row cut by the bottom screen edge keeps its own words; headings of the same words keep theirs', () {
      const String doc =
          '<a href="/c/build" title="Apps and automation" aria-label="Apps and automation">Apps and automation</a>\n'
          '<a href="/c/cloud" title="Cloud and DevOps" aria-label="Cloud and DevOps">Cloud and DevOps</a>\n'
          '<a href="/c/care" title="Care plans" aria-label="Care plans">Care plans</a>\n'
          '<h2>Apps and automation</h2>\n<h2>Cloud and DevOps</h2>\n<h2>Care plans</h2>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            // Painted across the edge (800): its box is cut to 20 px.
            _text('Apps and automation', <num>[36, 790.5, 216, 23], z: 3),
            // Painted wholly below the edge: their boxes are cut to 3 px.
            _text('Cloud and DevOps', <num>[36, 807.5, 129, 23], z: 4),
            _text('Care plans', <num>[205, 807.5, 74, 23], z: 5),
            _text('Apps and automation', <num>[20, 3000, 350, 34], z: 1),
            _text('Cloud and DevOps', <num>[20, 4000, 350, 34], z: 1),
            _text('Care plans', <num>[20, 5000, 350, 34], z: 1),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/c/build', 'name': 'Apps and automation', 'r': <num>[20, 780, 249, 20]},
            <String, Object?>{'k': 'a', 'href': '/c/cloud', 'name': 'Cloud and DevOps', 'r': <num>[20, 797, 161, 3]},
            <String, Object?>{'k': 'a', 'href': '/c/care', 'name': 'Care plans', 'r': <num>[189, 797, 106, 3]},
          ]),
        ]),
      );
      for (final (String words, num top) in <(String, num)>[
        ('Apps and automation', 3000),
        ('Cloud and DevOps', 4000),
        ('Care plans', 5000),
      ]) {
        final RegExpMatch? link =
            RegExp('<a id="(dva\\d+)"[^>]*><span id="(dvr\\d+)">$words</span></a>').firstMatch(out);
        expect(link, isNotNull, reason: '$words link\n$out');
        // The link is placed, with its own words in it, and its box reaches
        // the words painted in it rather than stopping at the screen's edge.
        expect(out, isNot(contains('#${link!.group(1)}{display:none')), reason: words);
        final RegExpMatch? box = RegExp('#${link.group(1)}\\{left:[^;]+;top:[^;]+;width:[^;]+;height:([\\d.]+)px').firstMatch(out);
        expect(box, isNotNull, reason: '$words link box\n$out');
        expect(double.parse(box!.group(1)!), greaterThanOrEqualTo(33), reason: words);
        expect(out, isNot(contains('#${link.group(2)}{display:none')), reason: words);
        expect(out, contains('#${link.group(2)}{left:16px;'), reason: words);
        // The heading holds its own words, painted where the heading is.
        final RegExpMatch? heading = RegExp('<h2><span id="(dvr\\d+)">$words</span></h2>').firstMatch(out);
        expect(heading, isNotNull, reason: '$words heading\n$out');
        expect(out, contains('#${heading!.group(1)}{left:20px;top:${top}px'), reason: words);
        // And nothing draws the words a second time as decoration.
        expect(out, isNot(contains('content:"$words"')), reason: words);
      }
    });

    // The same row cut by the right edge: the second link's box ends at the
    // screen (390), its words painted across it.
    test('a link cut by the right screen edge keeps its own words over a later heading of the same words', () {
      const String doc =
          '<a href="/c/build" title="Apps" aria-label="Apps">Apps</a>\n'
          '<a href="/c/cloud" title="Cloud and DevOps" aria-label="Cloud and DevOps">Cloud and DevOps</a>\n'
          '<h2>Cloud and DevOps</h2>\n';
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            _text('Apps', <num>[36, 110.5, 200, 23], z: 3),
            _text('Cloud and DevOps', <num>[316, 110.5, 129, 23], z: 4),
            _text('Cloud and DevOps', <num>[20, 3000, 350, 34], z: 1),
          ], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/c/build', 'name': 'Apps', 'r': <num>[20, 100, 249, 44]},
            <String, Object?>{'k': 'a', 'href': '/c/cloud', 'name': 'Cloud and DevOps', 'r': <num>[300, 100, 90, 44]},
          ]),
        ]),
      );
      final RegExpMatch? link =
          RegExp(r'<a id="(dva\d+)"[^>]*><span id="(dvr\d+)">Cloud and DevOps</span></a>').firstMatch(out);
      expect(link, isNotNull, reason: out);
      expect(out, contains('#${link!.group(2)}{left:16px;top:10.5px'), reason: out);
      final RegExpMatch? heading = RegExp(r'<h2><span id="(dvr\d+)">Cloud and DevOps</span></h2>').firstMatch(out);
      expect(heading, isNotNull, reason: out);
      expect(out, contains('#${heading!.group(1)}{left:20px;top:3000px'), reason: out);
      expect(out, isNot(contains('content:"Cloud and DevOps"')));
    });

    // EatingToday /recipes: every card title is the whole title in the
    // document, however the app cuts it short on screen, so find reaches it.
    test('text the app cuts short with an ellipsis is whole in the document', () {
      const String title = 'Smoky Party Jollof Rice with Peppered Grilled Croaker & Dodo';
      const String doc = '<a href="/recipes/jollof" title="Recipe for $title" aria-label="Recipe for $title">Recipe for $title</a>\n';
      final Map<String, Object?> clipped = _text(title, <num>[20, 300, 200, 48], z: 2)
        ..['ell'] = true
        ..['ml'] = 2
        ..['nw'] = false;
      final String out = dvSsrFirstLayout(
        doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[clipped], controls: <Map<String, Object?>>[
            <String, Object?>{'k': 'a', 'href': '/recipes/jollof', 'name': 'Recipe for $title', 'r': <num>[10, 290, 300, 80]},
          ]),
        ]),
      );
      expect(out, contains('<span id="dvr'), reason: out);
      expect(out, contains('>Smoky Party Jollof Rice with Peppered Grilled Croaker &amp; Dodo</span>'));
      final String run = RegExp(r'<span id="(dvr\d+)">Smoky').firstMatch(out)!.group(1)!;
      // Clamped to two lines as the app draws it: a box, not a cut string.
      expect(out, contains('display:-webkit-box'));
      expect(out, matches(RegExp('#$run\\{[^}]*-webkit-line-clamp:2')));
    });

    test('no capture for a width: the document is returned as it was', () {
      expect(dvSsrFirstLayout(_doc, _capture(<Map<String, Object?>>[])), _doc);
    });
  });

  // Tell Reels' landing (3.50.13): a screenshot the app picks by the theme's
  // brightness showed the light one in dark mode until Flutter took over,
  // and the 384 px copy on every screen. The first paint carries both
  // pictures and every copy of each, so the browser shows the one the
  // scheme and the screen need, at the box the app draws it in.
  group('a picture in the first paint', () {
    List<String> copies(String name) => <String>[
          for (final int width in <int>[32, 384, 640, 750, 1080]) 'assets/_dartvel/img/$width/assets/assets/$name.png',
          'assets/assets/$name.png',
        ];
    List<List<Object?>> set(String name) => <List<Object?>>[
          for (final (int, String) copy in <(int, String)>[
            (32, copies(name)[0]), (384, copies(name)[1]), (640, copies(name)[2]),
            (750, copies(name)[3]), (1080, copies(name)[4]), (1600, copies(name)[5]),
          ])
            <Object?>[copy.$1, copy.$2],
        ];
    Map<String, Object?> shot(List<num> rect, String name, int copy, {bool withSet = true}) => <String, Object?>{
          'k': 'i', 'r': rect, 'z': 2, 's': true,
          'src': 'assets/_dartvel/img/$copy/assets/assets/$name.png', 'fit': 'cover',
          if (withSet) 'set': set(name),
        };
    final List<num> narrow = <num>[16, 300, 358, 216];
    final List<num> wide = <num>[400, 300, 566, 340];
    String laidOut({String darkName = 'shot-dark', bool withSet = true}) => dvSsrFirstLayout(
          _doc,
          _capture(<Map<String, Object?>>[
            _width(390, <Map<String, Object?>>[
              _box(<num>[0, 0, 390, 800], '#ffffff'),
              shot(narrow, 'shot-light', 384, withSet: withSet),
            ], dark: <Map<String, Object?>>[
              _box(<num>[0, 0, 390, 800], '#000000'),
              shot(narrow, darkName, 384, withSet: withSet),
            ]),
            _width(1366, <Map<String, Object?>>[
              _box(<num>[0, 0, 1366, 800], '#ffffff'),
              shot(wide, 'shot-light', 640, withSet: withSet),
            ], dark: <Map<String, Object?>>[
              _box(<num>[0, 0, 1366, 800], '#000000'),
              shot(wide, darkName, 640, withSet: withSet),
            ]),
          ]),
        );
    String layerOf(String out) =>
        RegExp(r'<div class="dvp" aria-hidden="true">.*?</div>', dotAll: true).firstMatch(out)!.group(0)!;
    String attribute(String tag, String name) =>
        RegExp('\\s$name="([^"]*)"').firstMatch(tag)!.group(1)!.replaceAll('&#47;', '/');
    // What a `sizes` length comes to on a screen [viewport] wide.
    double sizeAt(String sizes, double viewport) {
      // The entries, split at the commas outside parentheses.
      final List<String> entries = <String>[];
      int depth = 0, start = 0;
      for (int index = 0; index < sizes.length; index++) {
        if (sizes[index] == '(') depth++;
        if (sizes[index] == ')') depth--;
        if (sizes[index] == ',' && depth == 0) {
          entries.add(sizes.substring(start, index).trim());
          start = index + 1;
        }
      }
      entries.add(sizes.substring(start).trim());
      String chosen = entries.last;
      for (final String entry in entries) {
        final Match? query = RegExp(r'^\(min-width:\s*([\d.]+)px\)\s*(.*)$').firstMatch(entry);
        if (query != null && viewport >= double.parse(query.group(1)!)) {
          chosen = query.group(2)!;
          break;
        }
      }
      final Match? linear = RegExp(r'^calc\((-?[\d.]+)px \+ (-?[\d.]+)vw\)$').firstMatch(chosen);
      if (linear != null) {
        return double.parse(linear.group(1)!) + double.parse(linear.group(2)!) * viewport / 100;
      }
      return double.parse(RegExp(r'^(-?[\d.]+)px$').firstMatch(chosen)!.group(1)!);
    }

    test('chosen by the theme carries both pictures, the dark one for a dark scheme', () {
      final String out = laidOut();
      final String layer = layerOf(out);
      final Match? picture = RegExp(r'<picture><source ([^>]*)><img ([^>]*)></picture>').firstMatch(layer);
      expect(picture, isNotNull, reason: layer);
      final String source = '<source ${picture!.group(1)}>';
      final String image = '<img ${picture.group(2)}>';
      expect(attribute(source, 'media'), '(prefers-color-scheme:dark)');
      expect(attribute(source, 'srcset'), contains('assets/_dartvel/img/384/assets/assets/shot-dark.png 384w'));
      expect(attribute(source, 'srcset'), isNot(contains('shot-light')));
      expect(attribute(image, 'src'), 'assets/_dartvel/img/384/assets/assets/shot-light.png');
      expect(attribute(image, 'srcset'), isNot(contains('shot-dark')));
      expect(image, contains('id="dvp'));
      // Not swapped by a stylesheet any more: one picture is fetched, in
      // every browser, and none replaces another.
      expect(out, isNot(contains('content:url(')));
      // The picture element takes no box of its own: the image is placed
      // at its captured box as before.
      expect(out, contains('.dvl .dvp>picture{display:contents}'));
      expect(out, contains('.dvl .dvp>picture>img'));
    });

    test('lists every copy a screen from the narrowest to a dense widest one can use', () {
      final String layer = layerOf(laidOut());
      final String image = RegExp(r'<img [^>]*>').firstMatch(layer)!.group(0)!;
      expect(
        attribute(image, 'srcset'),
        'assets/_dartvel/img/384/assets/assets/shot-light.png 384w, '
        'assets/_dartvel/img/640/assets/assets/shot-light.png 640w, '
        'assets/_dartvel/img/750/assets/assets/shot-light.png 750w, '
        'assets/_dartvel/img/1080/assets/assets/shot-light.png 1080w, '
        'assets/assets/shot-light.png 1600w',
        reason: 'the 32 px copy is smaller than the picture is ever drawn',
      );
      final String source = RegExp(r'<source [^>]*>').firstMatch(layer)!.group(0)!;
      expect(attribute(source, 'srcset'), contains('assets/assets/shot-dark.png 1600w'));
    });

    test('says how wide it is drawn at every screen width, as the stylesheet places it', () {
      final String layer = layerOf(laidOut());
      final String image = RegExp(r'<img [^>]*>').firstMatch(layer)!.group(0)!;
      final String sizes = attribute(image, 'sizes');
      expect(sizeAt(sizes, 390), closeTo(358, 0.5), reason: sizes);
      expect(sizeAt(sizes, 1366), closeTo(566, 0.5), reason: sizes);
      expect(sizeAt(sizes, 878), closeTo(358 + (566 - 358) * (878 - 390) / (1366 - 390), 0.5), reason: sizes);
      final String source = RegExp(r'<source [^>]*>').firstMatch(layer)!.group(0)!;
      expect(attribute(source, 'sizes'), sizes);
    });

    test('with no list of copies, the copies the app drew at each width', () {
      final String layer = layerOf(laidOut(withSet: false));
      final String image = RegExp(r'<img [^>]*>').firstMatch(layer)!.group(0)!;
      expect(
        attribute(image, 'srcset'),
        'assets/_dartvel/img/384/assets/assets/shot-light.png 384w, '
        'assets/_dartvel/img/640/assets/assets/shot-light.png 640w',
      );
    });

    test('the same in both schemes is one image', () {
      final String layer = layerOf(laidOut(darkName: 'shot-light'));
      expect(layer, isNot(contains('<picture')));
      expect(layer, isNot(contains('<source')));
      expect(RegExp(r'<img [^>]*srcset="[^"]*1600w"').hasMatch(layer), isTrue, reason: layer);
    });

    test('a picture with no copies is written as it always was', () {
      final String out = dvSsrFirstLayout(
        _doc,
        _capture(<Map<String, Object?>>[
          _width(390, <Map<String, Object?>>[
            <String, Object?>{'k': 'i', 'r': <num>[10, 10, 32, 32], 'z': 1, 's': false, 'src': 'assets/logo.png', 'fit': 'contain'},
          ]),
        ]),
      );
      expect(layerOf(out), matches(RegExp(r'<img id="dvp\d+" src="assets/logo.png" alt="" decoding="async">')));
    });
  });

  group('dvFindableHtml with a laid-out document', () {
    test('the style and the aria-hidden layer are not paragraphs', () {
      final String out = dvFindableHtml(
          '<div class="dvl"><style class="dvl-style">a{}</style><div class="dvp" aria-hidden="true"><i id="dvp1"></i></div><p>Text</p></div>');
      expect(out, contains('<style class="dvl-style">a{}</style><div class="dvp" aria-hidden="true"><i id="dvp1"></i></div>'
          '<section hidden="until-found" data-dv-anchor="0"><p>Text</p></section>'));
    });
  });
}
