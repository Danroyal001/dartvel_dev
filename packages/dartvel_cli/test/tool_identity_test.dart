// The name of the code the build is running, for caches whose values that
// code computes. A version number does not name it: a checkout of Dartvel
// changes the code under one version all day.
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:dartvel_cli/src/build/tool_identity.dart';
import 'package:test/test.dart';

void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('tool_identity'));
  tearDown(() => directory.deleteSync(recursive: true));

  test('a compiled CLI (a dart run snapshot or an executable) is named by its bytes', () {
    final File snapshot = File('${directory.path}/dartvel.dart-3.13.4.snapshot')..writeAsBytesSync(<int>[1, 2, 3]);
    final String? first = dvToolIdentityOf(script: snapshot.uri);
    expect(first, sha256.convert(<int>[1, 2, 3]).toString());

    snapshot.writeAsBytesSync(<int>[1, 2, 4]);
    expect(dvToolIdentityOf(script: snapshot.uri), isNot(first),
        reason: 'recompiled code is other code');

    final File exe = File('${directory.path}/dartvel')..writeAsBytesSync(<int>[9, 9]);
    expect(dvToolIdentityOf(script: exe.uri), sha256.convert(<int>[9, 9]).toString());
  });

  test('code run from its sources has no name: its caches are off', () {
    final File source = File('${directory.path}/dartvel.dart')..writeAsStringSync('void main() {}');
    expect(dvToolIdentityOf(script: source.uri), isNull);
    expect(dvToolIdentityOf(script: Uri.parse('data:application/dart;base64,AA==')), isNull);
    expect(dvToolIdentityOf(script: Uri.file('${directory.path}/gone.snapshot')), isNull);
  });
}
