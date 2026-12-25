// Writes a small fixture for the kernel crate's pre-lowering reader test
// (not a mirrored file; see ../README.md): reads capture.dart's
// `<in>.pre.dill` (the pre-lowering encoding, pre_lowering_binary.dart) and
// writes it back with only the libraries that are not `dart:` ones, so the
// platform is left out and the file stays a few kilobytes.
//
// Usage: dart --packages=<oracle package config> write_unlinked.dart
//            <in>.pre.dill <out>.dill
import 'dart:io';

import 'package:kernel/ast.dart';
import 'package:kernel/binary/ast_to_binary.dart';

import 'pre_lowering_binary.dart';

void main(List<String> args) {
  Component component = new Component();
  new PreLoweringBinaryBuilder(
    new File(args[0]).readAsBytesSync(),
  ).readPreLoweringComponent(component);
  BytesSink sink = new BytesSink();
  new PreLoweringBinaryPrinter(
    sink,
    libraryFilter: (Library library) => !library.importUri.isScheme('dart'),
  ).writeComponentFile(component);
  new File(args[1]).writeAsBytesSync(sink.builder.takeBytes());
}
