// The last confirmed session is kept in the device's own database, so it is
// there after a reload: IndexedDB in a browser, the local models' SQLite file
// on a device.
import 'package:dartvel_core/dartvel.dart' show MemoryDVDatabaseAdapter;
import 'package:dartvel_core/framework.dart' show DVLocalModels;
import 'package:dartvel_flutter/dartvel_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late MemoryDVDatabaseAdapter device;

  setUp(() {
    DVLocalModels.resetForTesting();
    device = MemoryDVDatabaseAdapter();
    DVLocalModels.install(database: () async => device);
  });
  tearDown(DVLocalModels.resetForTesting);

  test('what is written is read back after the app starts again', () async {
    await const DVRememberedSession().write('{"session":{}}');
    DVLocalModels.resetForTesting();
    DVLocalModels.install(database: () async => device);
    expect(await const DVRememberedSession().read(), '{"session":{}}');
  });

  test('writing again replaces it, and null forgets it', () async {
    await const DVRememberedSession().write('a');
    await const DVRememberedSession().write('b');
    expect(await const DVRememberedSession().read(), 'b');
    await const DVRememberedSession().write(null);
    expect(await const DVRememberedSession().read(), isNull);
  });
}
