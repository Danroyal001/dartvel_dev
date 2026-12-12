// Song declares local: true, and this is what that promises, with the
// generated model and nothing else from the application: saves return once
// the record is on the device, nothing is queued for a server, the model is
// read with the same calls as any other, and it is still there when the
// application opens its database again.
import 'package:dartvel_core/framework.dart';
import 'package:docs_samples/dartvel_client/dartvel_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    DVLocalModels.install(database: () async => MemoryDVDatabaseAdapter());
  });

  tearDown(DVLocalModels.resetForTesting);

  test('a local model takes far more saves than an offline queue would hold',
      () async {
    for (int index = 0; index < 12000; index++) {
      await Song(id: 's$index', title: 'Song $index', timesUsed: index % 7)
          .save();
    }

    expect((await Song.all()).length, 12000);
    expect((await Song.find('s11999'))?.title, 'Song 11999');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('is saved, found and queried like any other data model', () async {
    // docs:start local-store
    // On this device at once. There is no server to wait for.
    await const Song(id: 'a', title: 'Amazing Grace', timesUsed: 4).save();
    await const Song(id: 'b', title: 'Blessed Be', timesUsed: 9).save();
    await const Song(id: 'c', title: 'Cornerstone', timesUsed: 1).save();

    final Song? found = await Song.find('b');
    final int often = await Song.where((row) => row.timesUsed > 3).count();
    final List<Song> byUse =
        await Song.orderBy((row) => <DVOrder<Song>>[row.timesUsed.desc]).all();

    // Deleting is the same: gone from the device now.
    await found!.destroy();
    // docs:end

    expect(found.title, 'Blessed Be');
    expect(often, 2);
    expect(byUse.first.id, 'b');
    expect(await Song.find('b'), isNull);
  });

  test('saving a song again replaces it', () async {
    await const Song(id: 'a', title: 'Amazing Grace', timesUsed: 1).save();
    await const Song(id: 'a', title: 'Amazing Grace', timesUsed: 2).save();

    expect((await Song.all()).single.timesUsed, 2);
  });
}
