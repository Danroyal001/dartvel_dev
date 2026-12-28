// `dartvel infra check` reports a backup nobody has restored (DV-INFRA-004).
// There is one backup engine, the application's, and it records each
// verified restore in its data folder; the probe reads that record.
@TestOn('linux || mac-os')
library;

import 'dart:io';

import 'package:dartvel_cli/src/infra/ssh_host.dart';
import 'package:test/test.dart';

Future<String> probe(String root) async {
  final ProcessResult result =
      await Process.run('sh', <String>['-c', dvInfraRestoreProbe('shop', root: root)]);
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return '${result.stdout}'.trim();
}

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('dv_restore_probe_'));
  tearDown(() => root.deleteSync(recursive: true));

  void mark(String path, String value) {
    final File file = File('${root.path}$path')..parent.createSync(recursive: true);
    file.writeAsStringSync(value);
  }

  test('nothing recorded is no restore', () async {
    expect(await probe(root.path), 'restore -');
  });

  test("the application's record in its data folder is the one read", () async {
    mark('/var/lib/shop/backups/last-verified-restore', '1788000000\n');
    expect(await probe(root.path), 'restore 1788000000');
  });

  test('a record that is not a number is ignored, not reported', () async {
    mark('/var/lib/shop/backups/last-verified-restore', 'garbage');
    expect(await probe(root.path), 'restore -');
  });
}
