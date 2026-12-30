// A row of a list whose length changes by request keeps its mark through the
// build.
//
// The app marks each row `DVModifier.pageRow(name)`, which travels as the
// semantics identifier `dartvel:row|<name>` and the capture reads as the
// node's row. The document writes each row as one element around what it
// holds, so the server can lay out as many rows as a request has
// (dvFitPageRows in dartvel_core).
import 'package:dartvel_cli/src/build/semantic_html.dart';
import 'package:test/test.dart';

void main() {
  test('a row is one element around what it holds', () {
    expect(
      dvSemanticHtml(const <DVSemanticNode>[
        DVSemanticNode(row: 'rules', children: <DVSemanticNode>[DVSemanticNode(label: 'No smoking', role: 'slot:rule')]),
        DVSemanticNode(row: 'rules', children: <DVSemanticNode>[DVSemanticNode(label: 'Visitors leave by 10 pm', role: 'slot:rule')]),
      ]),
      '<div data-dv-row="rules">\n<p><span data-dv-slot="rule">No smoking</span></p>\n</div>\n'
      '<div data-dv-row="rules">\n<p><span data-dv-slot="rule">Visitors leave by 10 pm</span></p>\n</div>',
    );
  });

  test('a row that is a link is wrapped too, so the row and the link both survive', () {
    expect(
      dvSemanticHtml(const <DVSemanticNode>[DVSemanticNode(row: 'rooms', href: '/room/1', label: 'Garden Room')]),
      '<div data-dv-row="rooms">\n<a href="/room/1" title="Garden Room" aria-label="Garden Room">Garden Room</a>\n</div>',
    );
  });

  test('the row is read from the capture', () {
    expect(DVSemanticNode.fromJson(const <String, Object?>{'label': 'x', 'row': 'rules'}).row, 'rules');
  });

  test('a name that is not a plain word is not written into an attribute', () {
    expect(
      dvSemanticHtml(const <DVSemanticNode>[DVSemanticNode(row: 'x" onclick="y', label: 'No smoking')]),
      '<p>No smoking</p>',
    );
  });
}
