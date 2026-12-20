// What modules add to the application's menus and dashboard. A module adds a
// link or a card in its start function; the application lists what is there
// with DV.Modules.watch, and the list rebuilds when a module is switched on
// or off -- the module's entries come and go without the application
// knowing which modules exist.
import 'package:dartvel_core/dartvel.dart' show DVMemoryModuleStateStore;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Menu extends StatelessWidget {
  const _Menu();

  @override
  Widget build(BuildContext context) {
    final List<DVModuleLink> links =
        DV.Modules.watch(context, DVModuleSlots.navigation);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(children: <Widget>[
        for (final DVModuleLink link in links) Text(link.label),
      ]),
    );
  }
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
      order: 20,
    );
    DV.Modules.contribute(
      DVModuleSlots.navigation,
      const DVModuleLink(label: 'Home', target: DVRouteTarget('/')),
    );
  });

  testWidgets("a module's link leaves the menu when it is switched off",
      (WidgetTester tester) async {
    await tester.pumpWidget(const _Menu());
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);

    await tester.runAsync(() => DV.Modules.disable('reports'));
    await tester.pump();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Reports'), findsNothing);

    await tester.runAsync(() => DV.Modules.enable('reports'));
    await tester.pump();
    expect(find.text('Reports'), findsOneWidget);
  });

  test('the built-in slots are distinct', () {
    final Set<String> names = <String>{
      DVModuleSlots.navigation.name,
      DVModuleSlots.dashboard.name,
      DVModuleSlots.reports.name,
      DVModuleSlots.settings.name,
    };
    expect(names, hasLength(4));
  });

  test('a dashboard card carries a title and builds its body', () {
    final DVModuleCard card = DVModuleCard(
      title: 'Sales today',
      builder: (BuildContext context) => const SizedBox(),
    );
    expect(card.title, 'Sales today');
  });
}
