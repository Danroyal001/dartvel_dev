// DV.FileStorage on the filesystem it is standing on.
//
// The adapters were S3, Google Cloud Storage, Azure and a map in memory, so
// the one place every application already has -- a disk -- was the one place
// DV.FileStorage could not write. On a server that is the server's
// filesystem; on a device it is the directory the application owns. A bucket
// is one more adapter behind the same calls, and local is not a lesser case
// reached some other way.
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory root;
  late DVFileStorageAdapter storage;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('dartvel_local_storage_');
    storage = DVLocalFileStorageAdapter(root: root.path);
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('puts, gets, lists and deletes a file under the root', () async {
    await storage.put('notes/one.txt', <int>[104, 105]);

    expect(await storage.exists('notes/one.txt'), isTrue);
    expect(await storage.get('notes/one.txt'), <int>[104, 105]);
    expect(await storage.list(), <String>['notes/one.txt']);
    expect(await storage.list(prefix: 'other/'), isEmpty);

    await storage.delete('notes/one.txt');
    expect(await storage.exists('notes/one.txt'), isFalse);
  });

  test('a missing file is a 404, the way a bucket answers one', () async {
    expect(
      () => storage.get('nothing.txt'),
      throwsA(isA<DVFileStorageException>()
          .having((DVFileStorageException e) => e.statusCode, 'statusCode', 404)),
    );
  });

  test('a key cannot climb out of the root', () async {
    // The whole risk of a filesystem adapter: a key is data, often from a
    // request, and ../ in one would read or overwrite anything the process
    // can reach. Refused rather than resolved.
    for (final String key in <String>[
      '../escape.txt',
      'notes/../../escape.txt',
      '/etc/passwd',
    ]) {
      expect(
        () => storage.put(key, <int>[1]),
        throwsA(isA<DVFileStorageException>()),
        reason: '$key climbs out of the root',
      );
    }
    expect(File(p.join(p.dirname(root.path), 'escape.txt')).existsSync(), isFalse);
  });

  test('deleting what is not there is not an error', () async {
    // Same as every other adapter: delete is how you make sure it is gone.
    await storage.delete('never-existed.txt');
  });

  group('a save is atomic', () {
    test('a reader never sees half a file while one is replaced', () async {
      // writeAsBytes on the target truncates it first, so for the length of the
      // write a reader (or a crash) finds an empty or partial file. The save
      // has to put the whole new file in place in one step.
      const int size = 24 * 1024 * 1024;
      final List<int> before = List<int>.filled(size, 0xAA);
      final List<int> after = List<int>.filled(size, 0xBB);
      await storage.put('library/songs.json', before);

      final File target = File(p.join(root.path, 'library', 'songs.json'));
      bool writing = true;
      final List<String> torn = <String>[];
      final Future<void> reader = () async {
        while (writing) {
          final List<int> seen = await target.readAsBytes();
          final bool whole = seen.length == size &&
              seen.first == seen.last &&
              seen[size ~/ 2] == seen.first;
          if (!whole) torn.add('length ${seen.length}');
        }
      }();

      for (int round = 0; round < 6; round++) {
        await storage.put('library/songs.json', round.isEven ? after : before);
      }
      writing = false;
      await reader;

      expect(torn, isEmpty, reason: 'a reader saw a partly written file');
      expect(await storage.get('library/songs.json'), before);
    });

    test('a save that fails keeps the old file and leaves no temporary file',
        () async {
      await storage.put('library/songs.json', <int>[1, 2, 3]);
      // The target cannot be replaced by a file: a directory sits there.
      Directory(p.join(root.path, 'library', 'blocked')).createSync();

      await expectLater(
        storage.put('library/blocked', <int>[9, 9]),
        throwsA(isA<FileSystemException>()),
      );

      expect(await storage.get('library/songs.json'), <int>[1, 2, 3]);
      expect(
        Directory(p.join(root.path, 'library'))
            .listSync()
            .map((FileSystemEntity entity) => p.basename(entity.path))
            .toList()
          ..sort(),
        <String>['blocked', 'songs.json'],
      );
    });

    test('a temporary file left by a crash is not listed as a stored file',
        () async {
      await storage.put('library/songs.json', <int>[1]);
      File(p.join(root.path, 'library', '.songs.json.7f3a.dvtmp'))
          .writeAsBytesSync(<int>[1, 2]);

      expect(await storage.list(), <String>['library/songs.json']);
    });

    test('a saved file keeps its content for every size, empty included',
        () async {
      for (final int length in <int>[0, 1, 65536, 1000003]) {
        final List<int> bytes = List<int>.generate(length, (int i) => i % 251);
        await storage.put('sizes/$length.bin', bytes);
        expect(await storage.get('sizes/$length.bin'), bytes);
      }
    });
  });
}
