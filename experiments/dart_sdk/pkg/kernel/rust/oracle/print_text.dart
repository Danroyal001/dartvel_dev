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
// left to the test that needs it), and `<out dir>/<input name>.libraries.txt`:
// libraries printed one by one by a fresh printer with `writeLibraryFile`
// and `writeConstantTable`, as pkg/vm's `kernelLibraryToString` does.
//
// Usage: dart print_text.dart <out dir> <input.dill>...
import 'dart:io';

import 'package:kernel/binary/ast_from_binary.dart';
import 'package:kernel/kernel.dart' show Component, Library;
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

    // Each library on its own, as pkg/vm's `kernelLibraryToString` prints it
    // (without its URI replacements): every library of the platform and of
    // hello-aot.dill, the non-`dart:` libraries of the others; none of an
    // unlinked `.part`, whose references upstream's import table cannot
    // follow (`Reference.asProcedure` throws).
    final bool all = name == 'vm_platform.dill' || name == 'hello-aot.dill';
    final StringBuffer libraries = StringBuffer();
    for (final Library library in component.libraries) {
      if (name.endsWith('.part')) break;
      if (!all && library.importUri.isScheme('dart')) continue;
      libraries.writeln('=== ${library.importUri}');
      final Printer printer = Printer(libraries, showMetadata: true);
      printer.writeLibraryFile(library);
      printer.writeConstantTable(component);
    }
    File('${out.path}/$name.libraries.txt').writeAsStringSync('$libraries');
  }
}
