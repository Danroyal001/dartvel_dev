// The build's layout capture reads each page again with each module on it
// switched off (`__dartvelCapture.modulesOff`), so the server-rendered page
// can move what follows a switched-off module's card to where the app draws
// it then. The app takes the switch as it takes one from its server: what
// the module added goes, and it comes back when the capture puts it back.
import 'package:dartvel_core/dartvel.dart' show DVMemoryModuleStateStore;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:dartvel_flutter/src/modules/module_slots.dart' show dvCaptureModulesOff;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Menu extends StatelessWidget {
  const _Menu();

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: Column(children: <Widget>[
          for (final DVModuleLink link in DV.Modules.watch(context, DVModuleSlots.navigation)) Text(link.label),
        ]),
      );
}

void main() {
  setUp(() async {
    DV.Modules.resetForTesting();
    for (final String id in <String>['blog', 'gallery']) {
      DV.Modules.register(id: id, mountPath: '/$id', config: const <String, Object?>{'deployment': 'embedded', 'version': '1'});
    }
    await DV.Modules.boot(DVMemoryModuleStateStore());
    DV.Modules('blog').contribute(DVModuleSlots.navigation, const DVModuleLink(label: 'Blog', target: DVRouteTarget('/blog')));
    DV.Modules('gallery').contribute(DVModuleSlots.navigation, const DVModuleLink(label: 'Gallery', target: DVRouteTarget('/gallery')));
  });

  // The capture always puts the app back when it is done.
  tearDown(() => dvCaptureModulesOff(const <String>[]));

  testWidgets('a module the capture switches off leaves the page', (WidgetTester tester) async {
    await tester.pumpWidget(const _Menu());
    expect(dvCaptureModulesOff(<String>['blog']), isTrue);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(find.text('Blog'), findsNothing);
    expect(find.text('Gallery'), findsOneWidget);
  });

  testWidgets('one at a time: the next switch puts the one before back', (WidgetTester tester) async {
    await tester.pumpWidget(const _Menu());
    dvCaptureModulesOff(<String>['blog']);
    dvCaptureModulesOff(<String>['gallery']);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(find.text('Blog'), findsOneWidget);
    expect(find.text('Gallery'), findsNothing);
  });

  testWidgets('none puts the app back as it was', (WidgetTester tester) async {
    await DV.Modules.disable('gallery');
    await tester.pumpWidget(const _Menu());
    dvCaptureModulesOff(<String>['blog']);
    dvCaptureModulesOff(const <String>[]);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(find.text('Blog'), findsOneWidget);
    expect(find.text('Gallery'), findsNothing, reason: 'it was off before the capture');
  });

  test('a module the app does not have is refused', () {
    expect(dvCaptureModulesOff(<String>['shop']), isFalse);
  });
}
