// A list whose length changes by request in the SSR-first layout. Its rows'
// words are the document's (each row a `<div data-dv-row>`, written by the
// capture), but each row's card is a piece of the aria-hidden layer. Each
// piece painted inside a row at every width carries the row and its index,
// so the server can repeat it with a row the request adds and leave it out
// with a row the request does not have (dvFitPageRows).
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

Map<String, Object?> _text(String text, List<num> rect) => <String, Object?>{
      'k': 't', 'r': rect, 'z': 2, 's': true, 'text': text,
      'runs': <Map<String, Object?>>[<String, Object?>{'t': text, 'f': 'Inter', 'fs': 16, 'fw': 400, 'c': '#111111'}],
      'al': 'left', 'lines': 1, 'lh': 24, 'nw': true,
    };

Map<String, Object?> _box(List<num> rect, String colour) =>
    <String, Object?>{'k': 'b', 'r': rect, 'z': 1, 's': true, 'bg': colour, 'rad': <num>[16, 16, 16, 16]};

const String _doc = '<h2>House rules</h2>\n'
    '<div data-dv-row="rules">\n<p><span data-dv-slot="rule">No smoking</span></p>\n</div>\n'
    '<div data-dv-row="rules">\n<p><span data-dv-slot="rule">Visitors leave by 10 pm</span></p>\n</div>\n'
    '<p>Call the front desk</p>\n';

String _layout() => dvSsrFirstLayout(_doc, <String, Object?>{
      'widths': <Map<String, Object?>>[
        for (final int width in <int>[390, 1366])
          <String, Object?>{
            'width': width,
            'height': 800,
            'light': <String, Object?>{
              'width': width,
              'height': 800,
              'items': <Map<String, Object?>>[
                _text('House rules', <num>[20, 20, 300, 40]),
                _box(<num>[20, 100, 300, 40], '#eeeeee'),
                _text('No smoking', <num>[30, 108, 200, 24]),
                _box(<num>[20, 150, 300, 40], '#eeeeee'),
                _text('Visitors leave by 10 pm', <num>[30, 158, 200, 24]),
                _text('Call the front desk', <num>[20, 240, 300, 24]),
              ],
            },
            'controls': <Map<String, Object?>>[
              <String, Object?>{'k': 'w', 'name': 'rules', 'r': <num>[20, 100, 300, 40]},
              <String, Object?>{'k': 'w', 'name': 'rules', 'r': <num>[20, 150, 300, 40]},
            ],
          },
      ],
    });

void main() {
  test("each row's card carries the row and its index", () {
    final String out = _layout();
    expect(RegExp(r'<i id="dvp\d+" data-dv-row="rules\|0"></i>').allMatches(out), hasLength(1));
    expect(RegExp(r'<i id="dvp\d+" data-dv-row="rules\|1"></i>').allMatches(out), hasLength(1));
    expect(out, contains('<div data-dv-row="rules">'));
  });

  test('a request with three rules gets three cards, and what follows moves down a row', () {
    final String out = _layout();
    final String? fitted = dvFitPageRows(out, <String, List<Map<String, String>>>{
      'rules': <Map<String, String>>[
        <String, String>{'rule': 'Pets are welcome'},
        <String, String>{'rule': 'Quiet after 11 pm'},
        <String, String>{'rule': 'Check out by noon'},
      ],
    });
    expect(fitted, isNotNull);
    expect(fitted, contains('>Check out by noon</span>'));
    expect(fitted, isNot(contains('No smoking')));
    expect(RegExp(r'<i id="dvp\d+_2" data-dv-row="rules\|2"></i>').allMatches(fitted!), hasLength(1));
    final String desk = RegExp(r'id="(dvr\d+)"[^>]*>(?:<[^>]+>)*Call the front desk').firstMatch(fitted)!.group(1)!;
    expect(fitted, contains('#$desk{top:'));
  });

  test('a request with one rule gets one card', () {
    final String? fitted = dvFitPageRows(_layout(), <String, List<Map<String, String>>>{
      'rules': <Map<String, String>>[<String, String>{'rule': 'Pets are welcome'}],
    });
    expect(RegExp(r'data-dv-row="rules\|').allMatches(fitted!), hasLength(1));
    expect(fitted, isNot(contains('Visitors leave')));
  });

  test("a new row's card looks like the others", () {
    final String fitted = dvFitPageRows(_layout(), <String, List<Map<String, String>>>{
      'rules': <Map<String, String>>[for (final String rule in <String>['a', 'b', 'c']) <String, String>{'rule': rule}],
    })!;
    final String clone = RegExp(r'<i id="(dvp\d+_2)"').firstMatch(fitted)!.group(1)!;
    expect(fitted, matches(RegExp('#$clone\\{[^}]*#eeeeee')));
  });

  test("words a row's card paints from a slot say the request's, and are not the capture's sample", () {
    final String layout = _layout();
    final String card = RegExp(r'<i id="(dvp\d+)" data-dv-row="rules\|0"').firstMatch(layout)!.group(1)!;
    final String painted = layout
        .replaceFirst('</style>', '#$card::before{content:"No smoking"}</style>')
        .replaceFirst('<i id="$card" data-dv-row="rules|0">', '<i id="$card" data-dv-row="rules|0" data-dv-data="[&quot;No smoking&quot;]">');
    final String fitted = dvFitPageRows(painted, <String, List<Map<String, String>>>{
      'rules': <Map<String, String>>[<String, String>{'rule': 'Pets are welcome'}],
    })!;
    expect(fitted, contains('#$card::before{content:"Pets are welcome"}'));
    expect(fitted, isNot(contains('No smoking')));
    expect(fitted, contains('<i id="$card" data-dv-row="rules|0">'));
  });

  test("a row's picture is the request's, given as @src", () {
    final String layout = _layout();
    final String card = RegExp(r'<i id="(dvp\d+)" data-dv-row="rules\|0"></i>').firstMatch(layout)!.group(1)!;
    final String pictured = layout.replaceFirst('<i id="$card" data-dv-row="rules|0"></i>', '<img id="$card" data-dv-row="rules|0" src="/api/rooms/photo?id=sample" alt="">');
    final String fitted = dvFitPageRows(pictured, <String, List<Map<String, String>>>{
      'rules': <Map<String, String>>[
        <String, String>{'rule': 'a', '@src': '/api/rooms/photo?id=garden'},
        <String, String>{'rule': 'b', '@src': 'javascript:alert(1)'},
      ],
    })!;
    expect(fitted, contains('src="/api/rooms/photo?id=garden"'));
    expect(fitted, isNot(contains('id=sample')));
    expect(fitted, isNot(contains('javascript:')));
  });

  // A row repeated per request shows the request's picture (@src): a list of
  // the capture's own copies, or a second picture for a dark scheme, would
  // show the sample's instead, so a row's picture stays one plain image.
  test("a row's picture lists no copies of the sample's", () {
    Map<String, Object?> photo(String name) => <String, Object?>{
          'k': 'i', 'r': <num>[20, 100, 40, 40], 'z': 2, 's': true, 'fit': 'cover',
          'src': 'assets/_dartvel/img/48/assets/assets/$name.png',
          'set': <List<Object?>>[<Object?>[48, 'assets/_dartvel/img/48/assets/assets/$name.png'], <Object?>[96, 'assets/assets/$name.png']],
        };
    final String out = dvSsrFirstLayout(_doc, <String, Object?>{
      'widths': <Map<String, Object?>>[
        <String, Object?>{
          'width': 390,
          'height': 800,
          'light': <String, Object?>{'items': <Map<String, Object?>>[_box(<num>[20, 100, 300, 40], '#eeeeee'), photo('room')]},
          'dark': <String, Object?>{'items': <Map<String, Object?>>[_box(<num>[20, 100, 300, 40], '#222222'), photo('room-dark')]},
          'controls': <Map<String, Object?>>[
            <String, Object?>{'k': 'w', 'name': 'rules', 'r': <num>[20, 100, 300, 40]},
          ],
        },
      ],
    });
    final String image = RegExp(r'<img [^>]*data-dv-row="rules\|0"[^>]*>').firstMatch(out)!.group(0)!;
    expect(image, isNot(contains('srcset')));
    expect(out, isNot(contains('<picture')));
  });
}
