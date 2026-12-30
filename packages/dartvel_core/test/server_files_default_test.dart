// Where DV.FileStorage keeps files on a server whose application chose no
// store: on disk in the server's data folder, the same place for a
// web-server binary and for `dartvel dev`, so a restart keeps every file
// (Studio's Media uploads among them).
import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory data;

  setUp(() {
    data = Directory.systemTemp.createTempSync('dv_server_files_');
    DV.FileStorage.configure(DVMemoryFileStorageAdapter());
  });

  tearDown(() {
    DV.FileStorage.configure(DVMemoryFileStorageAdapter());
    data.deleteSync(recursive: true);
  });

  test('the in-memory default moves to files in the data folder', () async {
    expect(dvKeepServerFilesIn(data.path), isTrue);
    final DVFileStorageAdapter adapter = DV.FileStorage.adapter;
    expect(adapter, isA<DVLocalFileStorageAdapter>());
    expect((adapter as DVLocalFileStorageAdapter).root, p.join(data.path, 'files'));
    await DV.FileStorage.put('uploads/cat.png', <int>[1, 2, 3]);
    expect(File(p.join(data.path, 'files', 'uploads', 'cat.png')).readAsBytesSync(), <int>[1, 2, 3]);
  });

  test('a store the application configured is kept', () {
    final DVMemoryFileStorageAdapter chosen = _Bucket();
    DV.FileStorage.configure(chosen);
    expect(dvKeepServerFilesIn(data.path), isFalse);
    expect(DV.FileStorage.adapter, same(chosen));
  });
}

/// Not the default: an application's own store that happens to be in memory.
class _Bucket extends DVMemoryFileStorageAdapter {}
