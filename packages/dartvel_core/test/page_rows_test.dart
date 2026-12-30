// A list whose length changes by request (`.pageRows(name)` in the app):
// the server lays out as many rows as the request has, from the rows the
// build captured, and moves what follows by the rows it added or removed.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

// Two house rules, 30px apart on a phone, 40px apart from 768 wide; a footer
// below them; the panel around them; the decor piece painted for each rule.
const String _captured = '<div class="dvl"><style class="dvl-style">'
    '@media screen and (scripting:enabled){html:not([data-dv-app]):not([data-dv-plain]){'
    '.dvl{height:500px}'
    '#dvp1{left:0px;top:90px;width:300px;height:100px}'
    '#dvp2{left:10px;top:100px;width:8px;height:8px}'
    '#dvp3{left:10px;top:130px;width:8px;height:8px}'
    '#dvr1{left:20px;top:100px;width:200px;height:20px;font:400 16px/20px sans-serif}'
    '#dvr2{left:20px;top:130px;width:200px;height:20px;font:400 16px/20px sans-serif}'
    '#dvr3{left:20px;top:calc(200px + 1vw);width:200px;height:20px}'
    '#dvr0{left:20px;top:40px;width:200px;height:20px}'
    '@media (min-width:768px){'
    '#dvr1{left:20px;top:100px;width:400px;height:20px}'
    '#dvr2{left:20px;top:140px;width:400px;height:20px}'
    '#dvr3{left:20px;top:300px;width:400px;height:20px}'
    '}}}</style>'
    '<div class="dvp" aria-hidden="true"><i id="dvp1"></i>'
    '<i id="dvp2" data-dv-row="rules|0"></i><i id="dvp3" data-dv-row="rules|1"></i></div>'
    '<h2><span id="dvr0">House rules</span></h2>'
    '<div data-dv-row="rules"><p><span id="dvr1"><span data-dv-slot="rule">No smoking</span></span></p></div>'
    '<div data-dv-row="rules"><p><span id="dvr2"><span data-dv-slot="rule">Visitors leave by 10 pm</span></span></p></div>'
    '<p><span id="dvr3">Hotel system by SigmaDev</span></p>'
    '</div>';

List<Map<String, String>> _rules(List<String> rules) => <Map<String, String>>[
      for (final String rule in rules) <String, String>{'rule': rule},
    ];

void main() {
  test('the same number of rows: each row says the request\'s text, nothing moves', () {
    final String html = dvFitPageRows(_captured, <String, List<Map<String, String>>>{'rules': _rules(<String>['Pets welcome', 'Quiet after 11 pm'])})!;
    expect(html, contains('>Pets welcome</span>'));
    expect(html, contains('>Quiet after 11 pm</span>'));
    expect(html, isNot(contains('No smoking')));
    expect(html, isNot(contains('#dvr3{top:')));
  });

  test('more rows: the last row is repeated a row step on, and what follows moves down', () {
    final String html = dvFitPageRows(_captured, <String, List<Map<String, String>>>{'rules': _rules(<String>['A', 'B', 'C', 'D'])})!;
    expect(RegExp('data-dv-row="rules"').allMatches(html).length, 4, reason: 'four rows');
    expect(RegExp('data-dv-row="rules\\|').allMatches(html).length, 4, reason: 'and a decor piece each');
    expect(html, contains('>C</span>'));
    expect(html, contains('>D</span>'));
    // Each new row and its decor piece is placed: on a phone 30px a row.
    expect(html, contains('#dvr2_2{left:20px;top:160px;width:200px;height:20px}'));
    expect(html, contains('#dvr2_3{left:20px;top:190px;width:200px;height:20px}'));
    expect(html, contains('#dvp3_3{left:10px;top:190px;width:8px;height:8px}'));
    // From 768 wide, 40px a row.
    expect(html, contains('@media (min-width:768px){#dvr2_2{left:20px;top:180px;width:400px;height:20px}'));
    // The footer moves by two rows at each width; the panel grows; so does the page.
    expect(html, contains('#dvr3{top:calc(260px + 1vw)}'));
    expect(html, contains('#dvr3{top:380px}'));
    expect(html, contains('#dvp1{height:160px}'));
    expect(html, contains('.dvl{height:560px}'));
    // The heading above the rows stays put.
    expect(html, isNot(contains('#dvr0{top:')));
  });

  test('fewer rows: the rows past the request\'s are left out, and what follows moves up', () {
    final String html = dvFitPageRows(_captured, <String, List<Map<String, String>>>{'rules': _rules(<String>['Only one'])})!;
    expect(html, contains('>Only one</span>'));
    expect(html, isNot(contains('id="dvr2"')));
    expect(html, isNot(contains('id="dvp3"')));
    expect(html, contains('#dvr3{top:calc(170px + 1vw)}'));
    expect(html, contains('#dvr3{top:260px}'));
  });

  test('no rows: the list is left out and what follows closes the gap', () {
    final String html = dvFitPageRows(_captured, <String, List<Map<String, String>>>{'rules': const <Map<String, String>>[]})!;
    expect(html, isNot(contains('data-dv-row="rules"')));
    expect(html, contains('#dvr3{top:calc(140px + 1vw)}'));
  });

  test('a list it cannot lay out is refused, for the caller to serve the document instead', () {
    // One captured row says nothing of the step between rows.
    final String one = _captured.replaceFirst(RegExp('<div data-dv-row="rules"><p><span id="dvr2">.*?</div>'), '');
    expect(dvFitPageRows(one, <String, List<Map<String, String>>>{'rules': _rules(<String>['A', 'B'])}), isNull);
    // A list the page does not have.
    expect(dvFitPageRows(_captured, <String, List<Map<String, String>>>{'rooms': _rules(<String>['A'])}), isNull);
  });

  test('a row\'s text is escaped', () {
    final String html = dvFitPageRows(_captured, <String, List<Map<String, String>>>{'rules': _rules(<String>['<b>x</b>', 'y'])})!;
    expect(html, contains('&lt;b&gt;x&lt;/b&gt;'));
  });

  group('dvRenderPage', () {
    const String shell = '<!DOCTYPE html><html><head><title>x</title><style id="dartvel-ssr-first"></style></head><body><div id="app"></div></body></html>';
    const DVRoutePage route = DVRoutePage(route: '/', title: 'Home', html: _captured);

    test("a page with rows is the captured page with the request's rows", () {
      final String html = dvRenderPage(shell: shell, path: '/', route: route, data: DVPageData(
        title: 'Ibom Rest',
        document: const <DVDocumentBlock>[
          DVDocumentBlock.heading('House rules', level: 2),
          DVDocumentBlock.paragraph('Pets welcome'),
          DVDocumentBlock.paragraph('Quiet after 11 pm'),
          DVDocumentBlock.paragraph('Check out by noon'),
        ],
        rows: <String, List<Map<String, String>>>{'rules': _rules(<String>['Pets welcome', 'Quiet after 11 pm', 'Check out by noon'])},
      ));
      expect(html, contains('class="dvl"'));
      expect(html, contains('>Check out by noon</span>'));
      expect(html, isNot(contains('No smoking')));
    });

    test("a document that says what the page's slots and rows say is served laid out", () {
      final DVRoutePage slotted = DVRoutePage(
        route: '/',
        title: 'Home',
        html: _captured.replaceFirst('<span id="dvr0">House rules</span>', '<span id="dvr0"><span data-dv-slot="heading">House rules</span></span>'),
      );
      final String html = dvRenderPage(shell: shell, path: '/', route: slotted, data: DVPageData(
        title: 'Ibom Rest',
        document: const <DVDocumentBlock>[
          DVDocumentBlock.heading('Rules of Ibom Rest', level: 2),
          DVDocumentBlock.paragraph('Pets welcome'),
        ],
        slots: const <String, String>{'heading': 'Rules of Ibom Rest'},
        rows: <String, List<Map<String, String>>>{'rules': _rules(<String>['Pets welcome'])},
      ));
      expect(html, contains('class="dvl"'));
      expect(html, contains('>Rules of Ibom Rest</span>'));
      expect(html, isNot(contains('House rules')));
    });

    test("a link the request names by the same words goes where the request says", () {
      final DVRoutePage linked = DVRoutePage(
        route: '/',
        title: 'Home',
        html: _captured.replaceFirst(
          '<p><span id="dvr3">Hotel system by SigmaDev</span></p>',
          '<p><a id="dva0" href="tel:08000000100" data-dv-data="[&quot;0800 000 0100&quot;]"><span id="dvr3">Call <span data-dv-slot="phone">0800 000 0100</span></span></a></p>',
        ),
      );
      final String html = dvRenderPage(shell: shell, path: '/', route: linked, data: DVPageData(
        title: 'Ibom Rest',
        document: const <DVDocumentBlock>[
          DVDocumentBlock.heading('House rules', level: 2),
          DVDocumentBlock.link('Call 0803 555 0199', 'tel:08035550199'),
        ],
        slots: const <String, String>{'phone': '0803 555 0199'},
      ));
      expect(html, contains('class="dvl"'));
      expect(html, contains('href="tel:08035550199"'));
      expect(html, isNot(contains('08000000100')));
    });

    test("rows the capture cannot lay out leave the request's document as it is", () {
      final String html = dvRenderPage(shell: shell, path: '/', route: route, data: DVPageData(
        title: 'Ibom Rest',
        document: const <DVDocumentBlock>[DVDocumentBlock.paragraph('Pets welcome')],
        rows: <String, List<Map<String, String>>>{'rooms': _rules(<String>['x'])},
      ));
      expect(html, isNot(contains('class="dvl"')));
      expect(html, contains('Pets welcome'));
    });

    test('rows survive the page cache', () {
      final DVPageData data = DVPageData(title: 't', rows: <String, List<Map<String, String>>>{'rules': _rules(<String>['a'])});
      expect(DVPageData.fromJson(data.toJson()).rows, data.rows);
    });
  });
}
