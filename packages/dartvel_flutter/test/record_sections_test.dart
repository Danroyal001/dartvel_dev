// What modules add under a record on its page: DVRecordSections lists every
// enabled module's section for the record it is given (the comments under a
// blog post), and a module switched off takes its section away.
import 'package:dartvel_core/dartvel.dart' show DVMemoryModuleStateStore;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() async {
    DV.Modules.resetForTesting();
    DV.Modules.register(id: 'comments', mountPath: '/', config: const <String, Object?>{'deployment': 'embedded', 'version': '1'});
    await DV.Modules.boot(DVMemoryModuleStateStore());
    DV.Modules('comments').contribute(
      DVModuleSlots.recordSections,
      DVModuleRecordSection(
        title: 'Comments',
        builder: (BuildContext context, String record) => Text('Comments on $record'),
      ),
    );
  });

  testWidgets('every enabled section is drawn for the record, and goes when its module is off', (WidgetTester tester) async {
    await tester.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: DVRecordSections(record: 'blog/posts/rain'),
    ));
    expect(find.text('Comments on blog/posts/rain'), findsOneWidget);

    await tester.runAsync(() => DV.Modules.disable('comments'));
    await tester.pump();
    expect(find.text('Comments on blog/posts/rain'), findsNothing);
  });

  test('the record-sections slot is distinct from the others', () {
    expect(DVModuleSlots.recordSections.name, isNot(DVModuleSlots.dashboard.name));
  });
}
