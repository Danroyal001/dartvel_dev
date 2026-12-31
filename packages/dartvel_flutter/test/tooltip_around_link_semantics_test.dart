// A tooltip around a link keeps the link.
//
// The server-rendered page is built from the semantics tree (the CLI's
// semantics capture reads Flutter's <a> elements, semantic_html.dart writes
// them out). A report from Dartvel Cloud (31 Dec 2026) said signed-in pages
// had no <a> at all and blamed `Tooltip(child: DVNavLink(...))`. These pin
// what a tooltip does to a link's node: whichever way the tooltip is put on,
// there is still exactly one link node, with its destination, its own name,
// and focus, so Tab, a screen reader and the captured <a href> all have it.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpPage(WidgetTester tester, Widget subject) async {
  final GoRouter router = GoRouter(initialLocation: '/', routes: <RouteBase>[
    GoRoute(
      path: '/',
      builder: (BuildContext context, GoRouterState state) =>
          Scaffold(body: SelectionArea(child: Center(child: subject))),
    ),
    for (final String path in const <String>['/apps', '/apps/new', '/updates'])
      GoRoute(
        path: path,
        builder: (BuildContext context, GoRouterState state) => Text('at $path'),
      ),
  ]);
  DVNavigation.attach(router);
  addTearDown(DVNavigation.detach);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pump();
}

/// Every semantics node in the tree that says it is a link.
List<SemanticsNode> linkNodes(WidgetTester tester) {
  final List<SemanticsNode> found = <SemanticsNode>[];
  bool visit(SemanticsNode node) {
    if (node.getSemanticsData().flagsCollection.isLink) found.add(node);
    node.visitChildren(visit);
    return true;
  }

  visit(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
  return found;
}

/// The words a screen reader gets for [node]: its tooltip, then its label,
/// the order Flutter's web engine joins them into the element's name.
String spoken(SemanticsNode node) {
  final SemanticsData data = node.getSemanticsData();
  return <String>[data.tooltip, data.label].where((String words) => words.isNotEmpty).join('\n');
}

void main() {
  testWidgets('Tooltip(child: DVNavLink) keeps one link with its address and words', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await pumpPage(
      tester,
      const Tooltip(
        message: 'Back to all updates projects',
        child: DVNavLink(to: DVRouteTarget('/updates'), child: DVText('All updates')),
      ),
    );

    final List<SemanticsNode> links = linkNodes(tester);
    expect(links, hasLength(1), reason: 'the tooltip must not remove or split the link');
    final SemanticsData link = links.single.getSemanticsData();
    expect(link.linkUrl?.path, '/updates');
    expect(spoken(links.single), contains('All updates'));
    expect(link.flagsCollection.isFocusable, isTrue, reason: 'Tab still reaches the link');
    semantics.dispose();
  });

  testWidgets('Tooltip around a labelled DVNavLink keeps the label (the Cloud dashboard pattern)', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await pumpPage(
      tester,
      const Tooltip(
        message: 'Back to all updates projects',
        child: DVNavLink(
          to: DVRouteTarget('/updates'),
          semanticLabel: 'Back to all updates projects',
          child: DVText('Back'),
        ),
      ),
    );

    final List<SemanticsNode> links = linkNodes(tester);
    expect(links, hasLength(1));
    expect(links.single.getSemanticsData().linkUrl?.path, '/updates');
    expect(spoken(links.single), contains('Back to all updates projects'));
    semantics.dispose();
  });

  testWidgets('Tooltip around a link drawn as a button keeps the link', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await pumpPage(
      tester,
      Tooltip(
        message: 'Create a new app',
        child: DVNavLink(
          to: const DVRouteTarget('/apps/new'),
          child: DVBox(
            const DVText('New app'),
            const DVModifier().paddingSymmetric(horizontal: 16, vertical: 10).backgroundColor(Colors.indigo).rounded(8),
          ),
        ),
      ),
    );

    final List<SemanticsNode> links = linkNodes(tester);
    expect(links, hasLength(1));
    expect(links.single.getSemanticsData().linkUrl?.path, '/apps/new');
    expect(spoken(links.single), contains('New app'));
    semantics.dispose();
  });

  testWidgets('a .tooltip() modifier on the words inside a DVNavLink keeps the link', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await pumpPage(
      tester,
      DVNavLink(
        to: const DVRouteTarget('/apps'),
        child: const DVText('Apps').modifier(const DVModifier().tooltip('Your apps')),
      ),
    );

    final List<SemanticsNode> links = linkNodes(tester);
    expect(links, hasLength(1));
    expect(links.single.getSemanticsData().linkUrl?.path, '/apps');
    expect(spoken(links.single), contains('Apps'));
    semantics.dispose();
  });
}
