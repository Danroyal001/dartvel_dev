// A form an application draws itself (a comment box posting to a backend
// function) carries the same spam proof as Model.Form(): the guard is part of
// the public library, not only of the framework's own forms.
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('DVFormSpamGuard is exported, and runs a submission while it has no ticket', () async {
    final DVFormSpamGuard guard = DVFormSpamGuard(action: 'comment');
    expect(guard.action, 'comment');
    expect(await guard.submit(() => 42), 42);
    guard.dispose();
  });
}
