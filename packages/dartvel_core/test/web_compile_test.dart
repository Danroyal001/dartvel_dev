// dartvel_core compiles for the web.
//
// Every test in this package runs on the Dart VM, where an integer is 64 bits.
// dart2js has 53, and refuses a literal it cannot represent exactly -- the
// whole `dartvel build web-server` and every web build with it, from a line
// in a library the VM tests were perfectly happy with:
//
//   model_query.dart: The integer literal 0xcbf29ce484222325 can't be
//   represented exactly in JavaScript.
//
// A suite that only ever ran on the VM could not see it. This compiles what a
// browser build loads, with the compiler a browser build uses.
@Timeout(Duration(minutes: 8))
library;

import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('the library an application imports compiles with dart2js', () async {
    final Directory out = Directory.systemTemp.createTempSync('dv_web_compile_');
    addTearDown(() => out.deleteSync(recursive: true));
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>[
        'compile',
        'js',
        '--no-source-maps',
        '-o',
        '${out.path}/entry.js',
        'test/fixtures/web_compile_entry.dart',
      ],
    );
    expect(
      result.exitCode,
      0,
      reason: 'dart2js refused dartvel_core:\n${result.stdout}\n${result.stderr}',
    );
  });
}
