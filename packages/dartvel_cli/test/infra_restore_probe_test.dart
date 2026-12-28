// `dartvel infra check` reports a backup nobody has restored (DV-INFRA-004).
// The application's own backups record their checked restores in its data
// folder, so the probe has to read that record too: otherwise a host whose
// backups are checked every night is reported as never checked.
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

  test("the application's own record counts", () async {
    mark('/var/lib/shop/backups/last-verified-restore', '1788000000\n');
    expect(await probe(root.path), 'restore 1788000000');
  });

  test('the newer of the two records wins', () async {
    mark('/var/lib/dartvel-infra/shop/last-verified-restore', '1789000000');
    mark('/var/lib/shop/backups/last-verified-restore', '1788000000');
    expect(await probe(root.path), 'restore 1789000000');
    mark('/var/lib/shop/backups/last-verified-restore', '1790000000');
    expect(await probe(root.path), 'restore 1790000000');
  });

  test('a record that is not a number is ignored, not reported', () async {
    mark('/var/lib/shop/backups/last-verified-restore', 'garbage');
    expect(await probe(root.path), 'restore -');
  });
}
