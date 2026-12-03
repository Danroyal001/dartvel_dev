// Stage 0 of the CLI's bootstrap: writes lib/dartvel_client/commands.g.dart
// with the generator alone.
//
// The CLI's commands are @DVCommand functions, and the CLI imports the table
// generated from them, so `dartvel routes` cannot run until that table exists.
// The table is committed, and this is the way back when it is missing or no
// longer compiles: it imports the command generator and nothing that imports
// the table. Normally `dart run bin/dartvel.dart routes` regenerates it.
import 'dart:io';

import 'package:dartvel_cli/src/generators/command_generator.dart';
import 'package:path/path.dart' as p;

Future<void> main() async {
  final String root = p.dirname(p.dirname(Platform.script.toFilePath()));
  await CommandGenerator.generate(root: root, pkgName: 'dartvel_cli');
  stdout.writeln('Wrote ${p.relative(CommandGenerator.outputPath(root), from: root)}');
}
