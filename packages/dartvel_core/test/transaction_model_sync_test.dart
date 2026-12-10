// A change published from inside DV.transaction is delivered once the
// transaction commits, and never if it rolls back.
//
// Reversible Transactions: "Dartvel can reverse ... generated model-sync
// mutations". A watcher told about a write that was then rolled back holds a
// record that does not exist, and nothing ever corrects it.
import 'dart:async';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/framework.dart';
import 'package:test/test.dart';

class _Note {
  const _Note(this.id);
  final String id;
}

void main() {
  tearDown(() async {
    await DVModelSync.reset();
    DVTenants.reset();
  });

  test('a publish inside a transaction waits for the commit', () async {
    final List<String> seen = <String>[];
    final StreamSubscription<DVModelChange<_Note>> sub =
        DVModelSync.changes<_Note>().listen((DVModelChange<_Note> c) => seen.add(c.model.id));
    addTearDown(sub.cancel);

    await DVTransactionRunner()<void>((DVContext context) async {
      await DVModelSync.publish<_Note>(const _Note('n1'), kind: DVModelChangeKind.created);
      await Future<void>.delayed(Duration.zero);
      expect(seen, isEmpty, reason: 'not delivered while the transaction is open');
    });
    await Future<void>.delayed(Duration.zero);
    expect(seen, <String>['n1']);
  });

  test('a publish inside a transaction that rolls back is never delivered', () async {
    final List<String> seen = <String>[];
    final StreamSubscription<DVModelChange<_Note>> sub =
        DVModelSync.changes<_Note>().listen((DVModelChange<_Note> c) => seen.add(c.model.id));
    addTearDown(sub.cancel);

    await expectLater(
      DVTransactionRunner()<void>((DVContext context) async {
        await DVModelSync.publish<_Note>(const _Note('n1'), kind: DVModelChangeKind.created);
        throw StateError('rolled back');
      }),
      throwsStateError,
    );
    await Future<void>.delayed(Duration.zero);
    expect(seen, isEmpty);
  });

  test('a publish outside a transaction is immediate, as before', () async {
    final List<String> seen = <String>[];
    final StreamSubscription<DVModelChange<_Note>> sub =
        DVModelSync.changes<_Note>().listen((DVModelChange<_Note> c) => seen.add(c.model.id));
    addTearDown(sub.cancel);
    await DVModelSync.publish<_Note>(const _Note('n2'));
    await Future<void>.delayed(Duration.zero);
    expect(seen, <String>['n2']);
  });
}
