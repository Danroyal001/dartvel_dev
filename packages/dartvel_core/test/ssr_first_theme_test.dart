// SSR-first for a page the build could not capture: a parameterised route
// whose document the server writes on request from the application's data
// (ChopDesk's menu at /r/<slug>). There is no paint snapshot of that page,
// so it cannot be laid out box by box; it is laid out in the app's own look,
// worked out by the build from every page it did capture: the fonts, sizes,
// weights and colours the app gives a heading, a paragraph and a link, the
// column the app sets its text in at each width, and the space between
// blocks. Before, such a page was the plain reading column in the system font.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Map<String, Object?> _text(String text, List<num> rect,
        {String colour = '#111111', String family = 'Inter', num size = 16, int weight = 400, num lineHeight = 24}) =>
    <String, Object?>{
      'k': 't',
      'r': rect,
      'z': 1,
      's': true,
      'text': text,
      'runs': <Map<String, Object?>>[
        <String, Object?>{'t': text, 'f': family, 'fs': size, 'fw': weight, 'c': colour},
      ],
      'al': 'left',
      'lines': 1,
      'lh': lineHeight,
    };

Map<String, Object?> _width(int width, List<Map<String, Object?>> light, List<Map<String, Object?>> dark) =>
    <String, Object?>{
      'width': width,
      'height': 800,
      'light': <String, Object?>{'width': width, 'height': 800, 'items': light},
      'dark': <String, Object?>{'width': width, 'height': 800, 'items': dark},
      'controls': const <Object?>[],
    };

const String _doc = '<h1>Orders from your menu link</h1>\n'
    '<p>ChopDesk gives your buka a menu link.</p>\n'
    '<h2>How it works</h2>\n'
    '<p>Put your menu in.</p>\n';

Map<String, Object?> _page({required int gutter390, required int gutter1366}) => <String, Object?>{
      'widths': <Object?>[
        _width(390, <Map<String, Object?>>[
          _text('Orders from your menu link', <num>[gutter390, 90, 358, 80], size: 32, weight: 700, lineHeight: 40, colour: '#1a1410', family: 'Manrope'),
          _text('ChopDesk gives your buka a menu link.', <num>[gutter390, 186, 358, 48], colour: '#5a5048', family: 'Manrope'),
          _text('How it works', <num>[gutter390, 274, 200, 30], size: 22, weight: 600, lineHeight: 30, colour: '#1a1410', family: 'Manrope'),
          _text('Put your menu in.', <num>[gutter390, 316, 300, 24], colour: '#5a5048', family: 'Manrope'),
        ], <Map<String, Object?>>[
          _text('Orders from your menu link', <num>[gutter390, 90, 358, 80], size: 32, weight: 700, lineHeight: 40, colour: '#f5efe8', family: 'Manrope'),
          _text('ChopDesk gives your buka a menu link.', <num>[gutter390, 186, 358, 48], colour: '#bdb3a8', family: 'Manrope'),
          _text('How it works', <num>[gutter390, 274, 200, 30], size: 22, weight: 600, lineHeight: 30, colour: '#f5efe8', family: 'Manrope'),
          _text('Put your menu in.', <num>[gutter390, 316, 300, 24], colour: '#bdb3a8', family: 'Manrope'),
        ]),
        _width(1366, <Map<String, Object?>>[
          _text('Orders from your menu link', <num>[gutter1366, 110, 600, 56], size: 48, weight: 700, lineHeight: 56, colour: '#1a1410', family: 'Manrope'),
          _text('ChopDesk gives your buka a menu link.', <num>[gutter1366, 190, 1366 - 2 * gutter1366, 24], colour: '#5a5048', family: 'Manrope'),
          _text('How it works', <num>[gutter1366, 260, 200, 30], size: 22, weight: 600, lineHeight: 30, colour: '#1a1410', family: 'Manrope'),
          _text('Put your menu in.', <num>[gutter1366, 302, 300, 24], colour: '#5a5048', family: 'Manrope'),
        ], <Map<String, Object?>>[
          _text('Orders from your menu link', <num>[gutter1366, 110, 600, 56], size: 48, weight: 700, lineHeight: 56, colour: '#f5efe8', family: 'Manrope'),
          _text('ChopDesk gives your buka a menu link.', <num>[gutter1366, 190, 1366 - 2 * gutter1366, 24], colour: '#bdb3a8', family: 'Manrope'),
          _text('How it works', <num>[gutter1366, 260, 200, 30], size: 22, weight: 600, lineHeight: 30, colour: '#f5efe8', family: 'Manrope'),
          _text('Put your menu in.', <num>[gutter1366, 302, 300, 24], colour: '#bdb3a8', family: 'Manrope'),
        ]),
      ],
    };

void main() {
  group('a form with scripting off', formThemeTests);
  group('dvSsrFirstTheme', () {
    final String? theme = dvSsrFirstTheme(
      <(String, Map<String, Object?>)>[
        (_doc, _page(gutter390: 16, gutter1366: 93)),
        (_doc, _page(gutter390: 16, gutter1366: 93)),
      ],
      fonts: const <String, List<DVLayoutFont>>{
        'Manrope': <DVLayoutFont>[DVLayoutFont('assets/fonts/Manrope.ttf')],
      },
    );

    test('a heading, a paragraph in the fonts, sizes, weights and colours the app gives them', () {
      expect(theme, isNotNull);
      expect(theme, contains('.dvt h1{font:700 32px/40px "Manrope"'));
      expect(theme, contains('.dvt h2{font:600 22px/30px "Manrope"'));
      expect(theme, contains('.dvt p{font:400 16px/24px "Manrope"'));
      expect(theme, contains('color:#1a1410'));
      expect(theme, contains('color:#5a5048'));
      // The heading's size at a wide screen is the app's wide one.
      expect(theme, contains('.dvt h1{font:700 48px/56px "Manrope"'));
    });

    test('dark colours come from the dark capture', () {
      expect(theme, matches(RegExp(r'prefers-color-scheme:dark\)\{[^@]*\.dvt h1\{color:#f5efe8')));
      expect(theme, contains('color:#bdb3a8'));
    });

    // A length as the stylesheet writes it (`16px`, `calc(Apx + Bvw)`) on a
    // screen [width] wide.
    double at(String length, int width) {
      final RegExpMatch? calc = RegExp(r'calc\((-?[\d.]+)px \+ (-?[\d.]+)vw\)').firstMatch(length);
      if (calc != null) return double.parse(calc.group(1)!) + double.parse(calc.group(2)!) * width / 100;
      return double.parse(length.replaceAll('px', ''));
    }

    // The rules in force on a screen [width] wide: the base, then each
    // min-width block up to it.
    String rulesAt(int width) {
      final String body = theme!.substring(theme!.indexOf('html:not([data-dv-app]):not([data-dv-plain]){'));
      final int media = body.indexOf('@media (min-width:1366px)');
      return width >= 1366 ? body : body.substring(0, media);
    }

    String last(String rules, String property) =>
        RegExp('\\.dvt\\{[^}]*$property:([^;}]+)').allMatches(rules).last.group(1)!;

    test('the column the app sets its text in, at each width', () {
      expect(at(last(rulesAt(390), 'padding-left'), 390), closeTo(16, 0.5));
      expect(at(last(rulesAt(390), 'padding-right'), 390), closeTo(16, 0.5));
      expect(at(last(rulesAt(1366), 'padding-left'), 1366), closeTo(93, 0.5));
      expect(at(last(rulesAt(1366), 'padding-right'), 1366), closeTo(93, 0.5));
      // The first block starts where the app starts it.
      expect(at(last(rulesAt(390), 'padding-top'), 390), 90);
      expect(at(last(rulesAt(1366), 'padding-top'), 1366), 110);
    });

    // A heading takes the space the app leaves before and after it; the
    // space after a paragraph is the gap to the next paragraph, not to the
    // next section (measured on ChopDesk's menu, the first version used every
    // gap after a paragraph and left 60 px between the dishes of a list).
    test('the space the app leaves around a heading, at each width', () {
      // 390: h1 90 + 80 = 170, paragraph at 186: 16 after it; paragraph
      // 186 + 48 = 234, h2 at 274: 40 before it; h2 274 + 30 = 304,
      // paragraph at 316: 12 after it.
      expect(rulesAt(390), contains('.dvt h1{margin:0 0 16px'));
      expect(rulesAt(390), contains('.dvt h2{margin:40px 0 12px'));
      // 1366: h1 110 + 56 = 166, paragraph at 190: 24; 190 + 24 = 214, h2 at
      // 260: 46.
      expect(rulesAt(1366), contains('.dvt h1{margin:0 0 24px'));
      expect(rulesAt(1366), contains('.dvt h2{margin:46px 0 12px'));
      // No two paragraphs in a row were captured: the default.
      expect(rulesAt(390), isNot(contains('.dvt p{margin:0 0 40px')));
    });

    test("the app's own fonts, and only on a screen with scripting before the handover", () {
      expect(theme, contains('@font-face{font-family:"Manrope"'));
      expect(theme, contains('@media screen and (scripting:enabled){html:not([data-dv-app])'));
      expect(theme, isNot(contains('</style')));
    });

    // ChopDesk's landing page: paragraphs side by side in a grid, and the
    // last paragraph of one section above the first of the next. Neither is
    // the space between two paragraphs of one text; the theme took 96 px.
    test('the space between paragraphs is measured within one column of text', () {
      Map<String, Object?> page(List<Map<String, Object?>> items) =>
          <String, Object?>{'widths': <Object?>[_width(1366, items, items)]};
      const String grid = '<p>Put your menu in.</p>\n<p>Share the link.</p>\n<p>Cook and close.</p>\n'
          '<p>Paid your way.</p>\n<p>Walk-ins too.</p>\n';
      final String? css = dvSsrFirstTheme(<(String, Map<String, Object?>)>[
        (grid, page(<Map<String, Object?>>[
          _text('Put your menu in.', <num>[93, 600, 360, 48]),
          _text('Share the link.', <num>[494, 600, 360, 48]),
          _text('Cook and close.', <num>[895, 600, 360, 48]),
          // The next section, 200 px below.
          _text('Paid your way.', <num>[93, 848, 360, 24]),
          // A paragraph 12 px under the one above it, in the same column.
          _text('Walk-ins too.', <num>[93, 884, 360, 24]),
        ])),
      ]);
      expect(css, contains('.dvt p{margin:0 0 12px'));
    });

    // Studio's screens and data documents are more than headings and
    // paragraphs: labels, fields, buttons, tables, definition lists and
    // navigation. Each is in the app's body text, not the browser's default
    // font, and a field or a button looks like one in the app's colours.
    test('everything else in the document is in the body text the app paints', () {
      expect(theme, contains('.dvt{font:400 16px/24px "Manrope"'));
      expect(theme, matches(RegExp(r'\.dvt\{font:[^}]*;color:#5a5048\}')));
      expect(theme, matches(RegExp(r'prefers-color-scheme:dark\)\{[^@]*\.dvt\{color:#bdb3a8\}')));
      expect(theme, contains('.dvt *:is(input,select,textarea,button){font:inherit;color:inherit'));
      expect(theme, contains('.dvt table{border-collapse:collapse'));
      // A side rail (Studio's sections) beside the content on a wide
      // window, a row of links above it on a narrow one.
      expect(theme, contains('.dvt:has(>[data-dv-rail]){display:grid'));
      expect(theme, contains('.dvt [data-dv-rail] ul{list-style:none'));
      // A document laid out on the window (Studio) keeps the app's type
      // and colours but not the reading column measured from the pages:
      // full width beside its rail, a centred column without one.
      expect(theme, contains('.dvt[data-dv-layout=window]{padding:24px'));
      expect(theme, contains('.dvt[data-dv-layout=window]:not(:has(>[data-dv-rail])){'));
    });

    test('no capture: no theme', () {
      expect(dvSsrFirstTheme(const <(String, Map<String, Object?>)>[]), isNull);
    });
  });

  group('a data page on an SSR-first shell with a theme', () {
    final String theme = dvSsrFirstTheme(<(String, Map<String, Object?>)>[
      (_doc, _page(gutter390: 16, gutter1366: 93)),
    ])!;
    String shell(String head) => '<!DOCTYPE html><html><head><title>x</title>$head</head><body>'
        '<script src="flutter_bootstrap.js" async></script></body></html>';
    final String ssrHead = dvSsrFirstHead(background: '#FAF7F2', darkBackground: '#141210', accent: '#B83A12');
    const DVPageData data = DVPageData(title: 'Mma Nkoyo Kitchen: menu', document: <DVDocumentBlock>[
      DVDocumentBlock.heading('Mma Nkoyo Kitchen', level: 1),
      DVDocumentBlock.paragraph('Akwa Ibom soups, cooked fresh every morning.'),
    ]);

    test('is laid out in the theme, through the one render function', () {
      final String page = dvRenderPage(
        shell: shell('$ssrHead${dvSsrFirstThemeStyle(theme)}'),
        path: '/r/mma-nkoyo-kitchen',
        data: data,
      );
      expect(page, contains('class="dvt"'));
      expect(page, contains('Mma Nkoyo Kitchen'));
      expect(page, contains('Akwa Ibom soups, cooked fresh every morning.'));
    });

    test('without a theme it is the reading column it was', () {
      final String page = dvRenderPage(shell: shell(ssrHead), path: '/r/mma-nkoyo-kitchen', data: data);
      expect(page, isNot(contains('class="dvt"')));
    });

    test('a shell without SSR-first is never given the theme wrapper', () {
      final String page = dvRenderPage(shell: shell(dvSsrFirstThemeStyle(theme)), path: '/r/x', data: data);
      expect(page, isNot(contains('class="dvt"')));
    });
  });
  layoutWithThemeTests();
}

// A build lays every captured page out twice: once for its document and once
// for its part of the theme, the same layout of the same capture both times
// (35 seconds of a dartvel.dev rebuild on a busy machine). Laid out once,
// both must be exactly what the two passes give.
void layoutWithThemeTests() {
  test('one layout gives the document and the theme part the two passes give', () {
    final List<Map<String, Object?>> captures = <Map<String, Object?>>[
      _page(gutter390: 16, gutter1366: 120),
      _page(gutter390: 24, gutter1366: 180),
    ];
    final List<DVSsrThemePage?> once = <DVSsrThemePage?>[];
    for (final Map<String, Object?> capture in captures) {
      final ({String document, DVSsrThemePage? theme}) both = dvSsrFirstLayoutWithTheme(_doc, capture);
      expect(both.document, dvSsrFirstLayout(_doc, capture));
      expect(both.document, isNot(_doc), reason: 'the fixture has to be laid out');
      once.add(once.isEmpty ? both.theme : both.theme?.withoutLayout);
    }
    final String? expected = dvSsrFirstTheme(<(String, Map<String, Object?>)>[
      for (final Map<String, Object?> capture in captures) (_doc, capture),
    ]);
    expect(expected, isNotNull);
    expect(dvSsrFirstThemeFromPages(once), expected);
  });

  test('a capture with no widths is the document as it was and no theme part', () {
    final ({String document, DVSsrThemePage? theme}) both =
        dvSsrFirstLayoutWithTheme(_doc, <String, Object?>{'widths': <Object?>[]});
    expect(both.document, _doc);
    expect(both.theme, isNull);
  });
}

// With scripting off, a form in the page's column (the contact form, the
// blog's search) is the reading column's, and its fields and buttons were
// the browser's own grey boxes. They take the look the app gives them: the
// field's fill, border, corners and text, the button's colour and corners,
// light and dark, read off the pages the build captured.
const String _formDoc = '<h1>Get in touch</h1>\n<p>We answer within a day.</p>\n'
    '<p><label>Your name <input data-dv-field="Your name" aria-label="Your name" name="name"></label></p>\n'
    '<p><strong role="button" aria-label="Send message">Send message</strong></p>\n';

Map<String, Object?> _formPage({bool unfilled = false}) {
  Map<String, Object?> box(List<num> rect, String fill, String border) => <String, Object?>{
        'k': 'b',
        'r': rect,
        'z': 1,
        's': true,
        if (!unfilled) 'bg': fill,
        if (!unfilled) 'rad': <num>[12, 12, 12, 12],
        'bd': <Object?>[1, border],
      };
  Map<String, Object?> button(String fill) =>
      <String, Object?>{'k': 'b', 'r': <num>[16, 260, 160, 48], 'z': 1, 's': true, 'bg': fill, 'rad': <num>[24, 24, 24, 24]};
  List<Map<String, Object?>> items({required bool dark}) => <Map<String, Object?>>[
        _text('Get in touch', <num>[16, 90, 358, 40], size: 32, weight: 700, lineHeight: 40, colour: dark ? '#ffffff' : '#101010'),
        _text('We answer within a day.', <num>[16, 140, 358, 24], colour: dark ? '#cccccc' : '#333333'),
        box(<num>[16, 180, 358, 56], dark ? '#1e1e24' : '#f4f4f8', dark ? '#55555f' : '#c4c4d0'),
        button(dark ? '#9db4ff' : '#2244aa'),
        _text('Send message', <num>[40, 272, 112, 24], colour: dark ? '#0a1030' : '#ffffff', weight: 600),
      ];
  return <String, Object?>{
    'widths': <Object?>[
      <String, Object?>{
        'width': 390,
        'height': 800,
        'light': <String, Object?>{'width': 390, 'height': 800, 'items': items(dark: false)},
        'dark': <String, Object?>{'width': 390, 'height': 800, 'items': items(dark: true)},
        'controls': <Object?>[
          <String, Object?>{'k': 'f', 'name': 'Your name', 'r': <num>[16, 180, 358, 56]},
          <String, Object?>{'k': 'b', 'name': 'Send message', 'r': <num>[16, 260, 160, 48]},
        ],
      },
    ],
  };
}

void formThemeTests() {
  final String theme = dvSsrFirstTheme(<(String, Map<String, Object?>)>[(_formDoc, _formPage())])!;
  final String noScript = RegExp(r'@media \(scripting:none\)\{(.*)').firstMatch(theme)?.group(1) ?? '';

  test('fields and buttons are styled only for a browser with scripting off', () {
    expect(noScript, isNotEmpty);
  });

  test("a field has the app's fill, border and corners", () {
    expect(noScript, contains('textarea'));
    expect(noScript, contains('background-color:#f4f4f8'));
    expect(noScript, contains('border:1px solid #c4c4d0'));
    expect(noScript, contains('border-radius:12px'));
  });

  test("a button has the app's colour, corners and words", () {
    expect(noScript, contains('background-color:#2244aa'));
    expect(noScript, contains('border-radius:24px'));
    expect(noScript, contains('color:#ffffff'));
  });

  test('dark colours come from the dark capture', () {
    expect(noScript, contains('prefers-color-scheme:dark'));
    expect(noScript, contains('#1e1e24'));
    expect(noScript, contains('#9db4ff'));
  });

  // A field the app draws as a line or an outline, with no fill: the
  // reading column's own white (or dark) box and rounded corners stayed
  // under it, so the field was a filled box the app never paints, its words
  // pressed against the box's left edge.
  test('a field the app paints with no fill has none, and no corners', () {
    final String unfilled = dvSsrFirstTheme(<(String, Map<String, Object?>)>[(_formDoc, _formPage(unfilled: true))])!;
    final String rules = RegExp(r'@media \(scripting:none\)\{(.*)').firstMatch(unfilled)?.group(1) ?? '';
    final String light = RegExp(r'textarea,select\)\{([^}]*)\}').firstMatch(rules)!.group(1)!;
    expect(light, contains('background-color:transparent'));
    expect(light, contains('border-radius:0'));
    final String dark = rules.substring(rules.indexOf('prefers-color-scheme:dark'));
    expect(RegExp(r'textarea,select\)\{([^}]*)\}').firstMatch(dark)!.group(1)!, contains('background-color:transparent'));
  });

  test('hidden fields, ticks and the honeypot are left alone', () {
    expect(noScript, contains(':not([type=hidden])'));
    expect(noScript, contains(':not([type=checkbox])'));
  });
}
