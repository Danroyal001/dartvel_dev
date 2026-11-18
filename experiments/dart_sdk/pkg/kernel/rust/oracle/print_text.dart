// The upstream side of the text printer oracle (not a mirrored file; see
// ../README.md): reads each kernel component with this package's
// BinaryBuilder and prints it with lib/text/ast_to_text.dart, as
// tests/ast_to_text_oracle.rs does with the Rust port.
//
// For `<input>` it writes `<out dir>/<input name>.txt`:
//
//   `Printer(buffer, showMetadata: true).writeComponentFile(component)`,
//
// the printer and settings of pkg/vm's `kernelComponentToString` (which
// also replaces the main library's URI by its name; that replacement is
// left to the test that needs it).
//
// Usage: dart print_text.dart <out dir> <input.dill>...
import 'dart:io';

import 'package:kernel/binary/ast_from_binary.dart';
import 'package:kernel/kernel.dart' show Component;
import 'package:kernel/text/ast_to_text.dart';

void main(List<String> arguments) {
  if (arguments.length < 2) {
    stderr.writeln('usage: print_text.dart <out dir> <input.dill>...');
    exit(64);
  }
  final Directory out = Directory(arguments[0])..createSync(recursive: true);
  for (final String input in arguments.skip(1)) {
    final Component component = Component();
    BinaryBuilder(File(input).readAsBytesSync()).readComponent(component);
    final StringBuffer buffer = StringBuffer();
    Printer(buffer, showMetadata: true).writeComponentFile(component);
    final String name = input.substring(input.lastIndexOf('/') + 1);
    File('${out.path}/$name.txt').writeAsStringSync('$buffer');
  }
}
