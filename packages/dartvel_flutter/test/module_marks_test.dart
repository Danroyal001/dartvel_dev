// What a module contributes to a slot is marked in the semantics tree
// (`dartvel:module|<id>`), so the build's capture can tell it from what the
// application drew, and the server leaves it out of the captured page while
// the module is switched off. Without the mark the page kept a dead "Blog"
// link until the app took it over.
import 'package:dartvel_core/dartvel.dart' show DVMemoryModuleStateStore;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Page extends StatelessWidget {
  const _Page();

  @override
  Widget build(BuildContext context) {
    final List<DVModuleLink> links = DV.Modules.watch(context, DVModuleSlots.navigation);
    final List<DVModuleCard> cards = DV.Modules.watch(context, DVModuleSlots.dashboard);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(children: <Widget>[
        for (final DVModuleLink link in links) DVNavLink(to: link.target, child: Text(link.label)),
        for (final DVModuleCard card in cards) card.builder(context),
      ]),
    );
  }
}

/// The identifiers of [finder]'s semantics node and every node above it.
List<String> _identifiersAbove(WidgetTester tester, Finder finder) {
  final List<String> out = <String>[];
  SemanticsNode? node = tester.getSemantics(finder);
  while (node != null) {
    final String identifier = node.getSemanticsData().identifier;
    if (identifier.isNotEmpty) out.add(identifier);
    node = node.parent;
  }
  return out;
}

void main() {
  setUp(() async {
    DV.Modules.resetForTesting();
    DV.Modules.register(
      id: 'reports',
      mountPath: '/reports',
      config: const <String, Object?>{'deployment': 'embedded', 'version': '1'},
    );
    await DV.Modules.boot(DVMemoryModuleStateStore());
    DV.Modules('reports').contribute(
      DVModuleSlots.navigation,
      const DVModuleLink(label: 'Reports', target: DVRouteTarget('/reports')),
    );
    DV.Modules('reports').contribute(
      DVModuleSlots.dashboard,
      DVModuleCard(title: 'Sales', builder: (BuildContext context) => const Text('Sales this week')),
    );
    DV.Modules.contribute(
      DVModuleSlots.navigation,
      const DVModuleLink(label: 'Home', target: DVRouteTarget('/')),
    );
  });

  testWidgets("a module's link is marked with the module", (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(const _Page());
    expect(_identifiersAbove(tester, find.text('Reports')), contains('dartvel:module|reports'));
    semantics.dispose();
  });

  testWidgets("the application's own link is not", (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(const _Page());
    expect(_identifiersAbove(tester, find.text('Home')).where((String id) => id.startsWith('dartvel:module|')), isEmpty);
    semantics.dispose();
  });

  testWidgets("a module's card is marked around what it draws", (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(const _Page());
    expect(_identifiersAbove(tester, find.text('Sales this week')), contains('dartvel:module|reports'));
    semantics.dispose();
  });

  testWidgets('the link still goes where the module said', (WidgetTester tester) async {
    late List<DVModuleLink> links;
    await tester.pumpWidget(Builder(builder: (BuildContext context) {
      links = DV.Modules.watch(context, DVModuleSlots.navigation);
      return const SizedBox();
    }));
    expect(links.map((DVModuleLink link) => link.target.path), <String>['/reports', '/']);
    expect(links.map((DVModuleLink link) => link.label), <String>['Reports', 'Home']);
  });

  testWidgets("every card of a slot is a row of the slot, the application's own too", (WidgetTester tester) async {
    DV.Modules.contribute(
      DVModuleSlots.dashboard,
      DVModuleCard(title: 'Today', builder: (BuildContext context) => const Text('Arrivals today')),
    );
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(const _Page());
    expect(_identifiersAbove(tester, find.text('Sales this week')), contains('dartvel:row|dartvel.dashboard'));
    expect(_identifiersAbove(tester, find.text('Arrivals today')), contains('dartvel:row|dartvel.dashboard'));
    semantics.dispose();
  });
}
