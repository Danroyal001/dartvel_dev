// The server-rendered document laid out as the application lays the page
// out: rows, a side column beside the content that folds on a phone, the
// captured spacing, and each paragraph set as it was painted. The geometry
// and paint are what the capture reads from the running app at 1280 and 390
// pixels (semantics_capture.dart); this is what the document does with them.
import 'package:dartvel_cli/src/build/document_layout.dart';
import 'package:dartvel_cli/src/build/semantic_html.dart';
import 'package:dartvel_core/framework.dart' show DVDocumentTheme;
import 'package:test/test.dart';

const DVDocumentTheme _theme = DVDocumentTheme(
  background: '#ffffff',
  text: '#111827',
  primary: '#2f6bff',
  onPrimary: '#ffffff',
  muted: '#4b5563',
  fontFamily: 'Manrope',
);

DVSemanticNode n(String id,
        {String? role,
        int? level,
        String? label,
        String? href,
        List<DVSemanticNode> children = const <DVSemanticNode>[]}) =>
    DVSemanticNode(
        id: id,
        role: role,
        headingLevel: level,
        label: label,
        href: href,
        children: children);

/// A docs page as dartvel.dev draws it at 1280: a header row of links with
/// the search and GitHub pushed right, a 270 px menu beside the article, a
/// floating button.
final List<DVSemanticNode> _docs = <DVSemanticNode>[
  n('root', children: <DVSemanticNode>[
    n('logo', href: '/', label: 'Dartvel, home'),
    n('docs', href: '/docs', label: 'Docs'),
    n('features', href: '/features', label: 'Features'),
    n('search', role: 'button', label: 'Search the site'),
    n('github', href: 'https://github.com/x', label: 'GitHub'),
    n('menu', children: <DVSemanticNode>[
      n('m1', label: 'GETTING STARTED', level: 2),
      n('m2', href: '/docs', label: 'Getting started'),
      n('m3', href: '/docs/ui', label: 'UI and styling'),
    ]),
    n('article', children: <DVSemanticNode>[
      n('a1', label: 'APP'),
      n('a2', level: 1, label: 'UI and styling'),
      n('a3', label: 'Build screens from two widgets.'),
      n('a4', role: 'code', label: "const Widget greeting = DVText('Welcome back');"),
      n('a5', role: 'button', label: 'Copy'),
    ]),
  ]),
];

DVDocumentLayout _layout({bool menuOnPhone = false}) =>
    DVDocumentLayout.fromJson(<String, Object?>{
      'wide': <String, Object?>{
        'width': 1280,
        'rects': <String, Object?>{
          'root': <int>[0, 0, 1280, 3000],
          'logo': <int>[120, 23, 95, 24],
          'docs': <int>[233, 16, 50, 37],
          'features': <int>[300, 16, 76, 37],
          'search': <int>[850, 14, 155, 41],
          'github': <int>[1022, 19, 56, 32],
          'menu': <int>[0, 70, 270, 2900],
          'm1': <int>[32, 102, 140, 18],
          'm2': <int>[32, 128, 120, 22],
          'm3': <int>[32, 161, 110, 22],
          'article': <int>[270, 70, 1010, 2900],
          'a1': <int>[326, 110, 30, 16],
          'a2': <int>[326, 140, 260, 48],
          'a3': <int>[326, 204, 560, 26],
          'a4': <int>[326, 260, 680, 120],
          'a5': <int>[936, 268, 52, 32],
        },
      },
      'narrow': <String, Object?>{
        'width': 390,
        'rects': <String, Object?>{
          'root': <int>[0, 0, 390, 3000],
          'logo': <int>[16, 23, 95, 24],
          'article': <int>[0, 70, 390, 2900],
          if (menuOnPhone) 'menu': <int>[0, 70, 390, 400],
          'open-menu': <int>[330, 14, 44, 44],
        },
        'labels': <String, Object?>{
          'open-menu': <String>['button', 'Open the docs menu'],
        },
      },
      'paragraphs': <Object?>[
        <String, Object?>{'t': 'APP', 'r': <int>[326, 110, 30, 16], 'size': 13, 'weight': 700, 'color': '#2f6bff', 'spacing': 1.2},
        <String, Object?>{'t': 'UI and styling', 'r': <int>[326, 140, 260, 48], 'size': 40, 'weight': 700, 'color': '#111827', 'height': 1.1},
        <String, Object?>{'t': 'UI and styling', 'r': <int>[32, 161, 110, 22], 'size': 15, 'weight': 600, 'color': '#2f6bff'},
        <String, Object?>{'t': "const Widget greeting = DVText('Welcome back');", 'r': <int>[344, 276, 600, 24], 'size': 14, 'family': 'JetBrainsMono', 'color': '#c0caf5'},
      ],
      'boxes': <Object?>[
        <String, Object?>{'r': <int>[326, 260, 680, 120], 'color': '#0b1020', 'radius': 12},
        <String, Object?>{'r': <int>[936, 268, 52, 32], 'color': '#2f6bff', 'radius': 999},
      ],
    }, theme: _theme)!;

void main() {
  group('lines', () {
    test('children on one band are one line, left to right', () {
      expect(
        dvLines(<DVBox?>[
          const DVBox(120, 23, 95, 24),
          const DVBox(233, 16, 50, 37),
          const DVBox(0, 70, 270, 900),
          const DVBox(270, 70, 1010, 900),
          const DVBox(0, 1000, 100, 20),
        ]),
        <List<int>>[
          <int>[0, 1],
          <int>[2, 3],
          <int>[4],
        ],
      );
    });

    test('something below is a new line even when it is to the right', () {
      expect(
        dvLines(<DVBox?>[
          const DVBox(0, 0, 100, 20),
          const DVBox(200, 40, 100, 20),
        ]),
        <List<int>>[
          <int>[0],
          <int>[1],
        ],
      );
    });

    test('two tall children, one wide, are columns; a header row is not', () {
      expect(
          dvIsColumns(<DVBox>[
            const DVBox(0, 70, 270, 900),
            const DVBox(270, 70, 1010, 900),
          ], 1280),
          isTrue);
      expect(
          dvIsColumns(<DVBox>[
            const DVBox(120, 23, 95, 24),
            const DVBox(233, 16, 50, 37),
          ], 1280),
          isFalse);
    });

    test('a wide gap in a row pushes what follows to the far end', () {
      expect(
          dvPushIndex(<DVBox>[
            const DVBox(120, 23, 95, 24),
            const DVBox(233, 16, 50, 37),
            const DVBox(300, 16, 76, 37),
            const DVBox(850, 14, 155, 41),
            const DVBox(1022, 19, 56, 32),
          ]),
          3);
      expect(
          dvPushIndex(<DVBox>[
            const DVBox(0, 0, 50, 20),
            const DVBox(66, 0, 50, 20),
            const DVBox(132, 0, 50, 20),
          ]),
          isNull);
    });
  });

  group('the document', () {
    late String html;
    setUp(() => html = dvSemanticHtml(_docs, layout: _layout()));

    test('is framed, with its rules first', () {
      expect(html, startsWith('<style>'));
      expect(html, contains('<div class="dv-frame">'));
    });

    test('the header is a row, with the search pushed to the end', () {
      expect(html, contains('<div class="dv-row '));
      expect(
          RegExp(r'<button type="button" class="dv-js[^"]* dv-push"')
              .hasMatch(html),
          isTrue,
          reason: html);
    });

    test('the menu is a side column of its captured width', () {
      expect(html, contains('<div class="dv-cols '));
      expect(html, contains('--dv-side:270px'));
    });

    test('a menu the app hides on a phone folds there, named as the app names it',
        () {
      expect(html, contains('<details class="dv-side'));
      expect(html, contains('<summary>Open the docs menu</summary>'));
      final String shown = dvSemanticHtml(_docs, layout: _layout(menuOnPhone: true));
      expect(shown, isNot(contains('<details')));
      expect(shown, contains('<div class="dv-side'));
    });

    test('the article is the main column, and the skip link goes there', () {
      expect(html, contains('id="dv-main"'));
      expect(html, contains('<a class="dv-skip" href="#dv-main">Skip to content</a>'));
      // Its content starts 56 px in, as captured.
      expect(html, contains('padding-left:min(56px,5vw)'));
    });

    test('each paragraph is set as it was painted, in theme colours', () {
      expect(html, contains('font-size:40px;font-weight:700;line-height:1.1;'));
      // The eyebrow's blue is the theme's primary, so it follows dark mode.
      expect(html, contains('font-size:13px;font-weight:700;line-height:normal;'
          'letter-spacing:1.2px;color:var(--dv-primary);'));
      // Body-coloured text is not restated.
      expect(html, isNot(contains('color:#111827')));
    });

    test('the same words in the menu and the heading are set apart', () {
      // "UI and styling" is a 15 px menu link and a 40 px heading: matched by
      // place, not by order.
      expect(html, contains('font-size:15px;font-weight:600;'));
      final RegExpMatch heading =
          RegExp(r'<h1 id="ui-and-styling" class="([^"]+)"').firstMatch(html)!;
      final List<String> rules = <String>[
        for (final String cls in heading.group(1)!.split(' '))
          RegExp('\\.$cls\\{([^}]*)\\}').firstMatch(html)!.group(1)!,
      ];
      expect(rules.join(), contains('font-size:40px'));
    });

    test('code sits on its painted surface, in its own face', () {
      expect(html, contains('background:#0b1020;border-radius:12px;'));
      expect(html, contains('font-family:"JetBrainsMono"'));
    });

    test('a button on the theme primary is a filled button', () {
      expect(html, contains('class="dv-js dv-filled'));
    });

    test('the space between blocks is the captured space', () {
      // 204 - (140 + 48) = 16 px above the paragraph.
      expect(html, contains('margin-top:16px;'));
    });

    test('the words are the words of the plain document', () {
      String text(String h) => h
          .replaceAll(RegExp(r'<style>.*?</style>', dotAll: true), '')
          .replaceAll(RegExp(r'<[^>]+>'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .replaceAll('Skip to content ', '')
          .replaceAll('Open the docs menu ', '')
          .trim();
      expect(text(html), text(dvSemanticHtml(_docs)));
    });
  });

  group('a column of content', () {
    // The contact page of a `dartvel create` app with one page added: an app
    // bar, then a column inset 24 px. The column's own label holds the
    // paragraphs Flutter merged into it, one per line.
    final List<DVSemanticNode> page = <DVSemanticNode>[
      n('root', children: <DVSemanticNode>[
        n('bar', level: 1, label: 'Contact'),
        n('column',
            label: 'Tell us what you are building.\nThe platform you target\nHow to reach you',
            children: <DVSemanticNode>[
              n('h', level: 1, label: 'Get in touch'),
              n('h2', level: 2, label: 'What to include'),
              n('send', role: 'button', label: 'Send message'),
            ]),
      ]),
    ];
    DVDocumentLayout layout() => DVDocumentLayout.fromJson(<String, Object?>{
          'wide': <String, Object?>{
            'width': 1280,
            'rects': <String, Object?>{
              'root': <int>[0, 0, 1280, 800],
              'bar': <int>[16, 14, 77, 28],
              'column': <int>[0, 56, 1280, 578],
              'h': <int>[24, 80, 1232, 43],
              'h2': <int>[24, 140, 1232, 31],
              'send': <int>[24, 400, 1232, 32],
            },
          },
          'paragraphs': <Object?>[
            <String, Object?>{'t': 'Contact', 'r': <int>[16, 14, 77, 28], 'size': 22},
            <String, Object?>{'t': 'Get in touch', 'r': <int>[24, 80, 200, 43], 'size': 30, 'weight': 700},
            <String, Object?>{'t': 'Tell us what you are building.', 'r': <int>[24, 127, 600, 20], 'size': 14},
            <String, Object?>{'t': 'What to include', 'r': <int>[24, 160, 200, 31], 'size': 22},
            <String, Object?>{'t': 'The platform you target', 'r': <int>[24, 200, 200, 20], 'size': 14},
            <String, Object?>{'t': 'How to reach you', 'r': <int>[24, 230, 200, 20], 'size': 14},
          ],
        })!;

    test('the merged paragraphs are paragraphs, where they were painted', () {
      final String html = dvSemanticHtml(page, layout: layout());
      final List<String> order = <String>[
        'Get in touch', 'Tell us what you are building.', 'What to include',
        'The platform you target', 'How to reach you', 'Send message',
      ];
      int at = -1;
      for (final String text in order) {
        final int next = html.indexOf(text, at + 1);
        expect(next, greaterThan(at), reason: '"$text" out of order:\n$html');
        at = next;
      }
      expect(html, contains('>The platform you target</p>'));
    });

    test('a column inset from its edges keeps the inset', () {
      expect(dvSemanticHtml(page, layout: layout()),
          contains('padding-left:min(24px,5vw);padding-right:min(24px,5vw);'));
    });

    test('a button as wide as its column is as wide as its column', () {
      expect(dvSemanticHtml(page, layout: layout()), contains('width:100%;'));
    });

    test('the app bar title is set as it was painted', () {
      expect(dvSemanticHtml(page, layout: layout()), contains('font-size:22px'));
    });
  });

  test('no layout, no frame: the plain document', () {
    expect(dvSemanticHtml(_docs), isNot(contains('dv-frame')));
    expect(dvSemanticHtml(_docs), isNot(contains('<style>')));
  });
}
