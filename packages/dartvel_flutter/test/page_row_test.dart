// A row of a list whose length changes by request (a hotel's house rules,
// its rooms): marked so the build captures where each row is and the server
// can lay out as many rows as each request has.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/rendering.dart' show SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a row is its own node around its content, slots kept', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DVBox.list([
          for (final String rule in <String>['No smoking', 'Visitors leave by 10 pm'])
            DVText(rule).modifier(const DVModifier().pageSlot('rule').pageRow('rules')),
        ]),
      ),
    ));
    final List<SemanticsNode> rows = <SemanticsNode>[];
    void visit(SemanticsNode node) {
      if (node.identifier == 'dartvel:row|rules') rows.add(node);
      node.visitChildren((SemanticsNode child) {
        visit(child);
        return true;
      });
    }

    visit(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
    expect(rows, hasLength(2));
    final List<String> slots = <String>[];
    rows.first.visitChildren((SemanticsNode child) {
      slots.add('${child.identifier}=${child.label}');
      return true;
    });
    expect(slots, <String>['dartvel:slot:rule=No smoking']);
    handle.dispose();
  });

  testWidgets('a list marked pageRows makes each of its rows one, built or handed', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DVBox.list([
          DVBox.builder(<String>['Garden Room', 'River Suite', 'Loft'], (String room) => DVText(room).pageSlot('room')).pageRows('rooms'),
          DVBox.list([for (final String rule in <String>['No smoking', 'Quiet after 11 pm']) DVText(rule).pageSlot('rule')]).pageRows('rules'),
        ]),
      ),
    ));
    int count(String name) {
      int found = 0;
      void visit(SemanticsNode node) {
        if (node.identifier == 'dartvel:row|$name') found++;
        node.visitChildren((SemanticsNode child) {
          visit(child);
          return true;
        });
      }

      visit(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
      return found;
    }

    expect(count('rooms'), 3);
    expect(count('rules'), 2);
    handle.dispose();
  });

  test('a row name must be a plain word, or the server could not find it', () {
    expect(() => const DVModifier().pageRow('house rules'), throwsArgumentError);
  });
}
