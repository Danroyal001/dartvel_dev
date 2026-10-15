import 'dart:io';

import 'package:dartvel_core/dartvel.dart';
import 'package:dartvel_core/dv.dart' as server;
import 'package:test/test.dart';

void main() {
  test(
    'server named root rejects traversal and keeps keys beneath root',
    () async {
      final temp = Directory.systemTemp.createTempSync('dv-root-');
      final before = Directory.current;
      Directory.current = temp;
      try {
        expect(
          () => server.DV.FileStorage.root('../outside'),
          throwsArgumentError,
        );
        expect(
          () => server.DV.FileStorage.root('/absolute'),
          throwsArgumentError,
        );
        final storage = server.DV.FileStorage.root('data');
        await storage.put('one.txt', [65]);
        expect(await storage.get('one.txt'), [65]);
        expect(
          () => storage.get('../outside'),
          throwsA(isA<DVFileStorageException>()),
        );
      } finally {
        Directory.current = before;
        temp.deleteSync(recursive: true);
      }
    },
  );
}
