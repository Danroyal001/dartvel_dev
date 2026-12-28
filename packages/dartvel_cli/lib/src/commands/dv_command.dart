import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../dv/lowering.dart' show dvLineAndColumn;
import '../dv/lsp_bridge.dart';
import '../dv/project.dart';
import '../dv/union_check.dart' show dvDartSdkPath;

/// `dartvel dv`: the `.dv` language. `dartvel build`, `dartvel dev` and
/// `dartvel routes` already turn `.dv` files into Dart; these subcommands are
/// for doing it on its own, for errors at `.dv` lines, for the editor, and for
/// leaving `.dv`.
class DvCommand extends Command<void> {
  DvCommand() {
    addSubcommand(_DvBuildCommand());
    addSubcommand(_DvAnalyzeCommand());
    addSubcommand(_DvToDartCommand());
    addSubcommand(_DvLspCommand());
  }

  @override
  final String name = 'dv';

  @override
  final String description =
      'The .dv language: Dart with data classes, union types, as? and '
      'optional semicolons.';
}

void _printDiagnostics(String root, DvProjectResult result, StringSink out) {
  for (final d in result.diagnostics) {
    out.writeln(
      '${d.severity.name} - ${p.relative(d.path, from: root)}:${d.line}:'
      '${d.column} - ${d.message} - ${d.code}',
    );
  }
}

class _DvBuildCommand extends Command<void> {
  @override
  final String name = 'build';

  @override
  final String description =
      'Write the .dart file for every .dv file in the project.';

  @override
  Future<void> run() async {
    final root = Directory.current.path;
    final result = await buildDvProject(root);
    _printDiagnostics(root, result, stderr);
    stdout.writeln(
      '${result.files.length} .dv file(s), ${result.written} .dart file(s) '
      'written.',
    );
    if (result.errors.isNotEmpty) exitCode = 65;
  }
}

class _DvAnalyzeCommand extends Command<void> {
  @override
  final String name = 'analyze';

  @override
  final String description =
      'Run dart analyze on the project, with errors in generated files shown '
      'at their .dv lines.';

  @override
  Future<void> run() async {
    exitCode = await runDvAnalyze(Directory.current.path, out: stdout);
  }
}

class _DvToDartCommand extends Command<void> {
  @override
  final String name = 'to-dart';

  @override
  final String description =
      'Leave .dv: replace every .dv file with the Dart it stands for.';

  @override
  Future<void> run() async {
    final root = Directory.current.path;
    final result = await convertDvProjectToDart(root);
    _printDiagnostics(root, result, stderr);
    if (result.errors.isNotEmpty) {
      stderr.writeln('Nothing changed: fix the errors above first.');
      exitCode = 65;
      return;
    }
    stdout.writeln(
      'Replaced ${result.files.length} .dv file(s) with Dart. The project now '
      'builds with the stock Dart and Flutter tools.',
    );
  }
}

class _DvLspCommand extends Command<void> {
  @override
  final String name = 'lsp';

  @override
  final String description =
      'The .dv language server for editors (speaks LSP on stdin and stdout).';

  @override
  Future<void> run() async {
    exitCode = await runDvLanguageServer();
  }
}

/// One `dart analyze --format=machine` line, moved to the `.dv` file when it
/// is about a generated file.
final class DvAnalyzerLine {
  const DvAnalyzerLine({
    required this.severity,
    required this.code,
    required this.path,
    required this.line,
    required this.column,
    required this.message,
  });
  final String severity;
  final String code;
  final String path;
  final int line;
  final int column;
  final String message;

  @override
  String toString() => '$severity - $path:$line:$column - $message - $code';
}

/// Parses one machine-format line (`SEVERITY|TYPE|CODE|FILE|LINE|COL|LENGTH|
/// MESSAGE`) and maps it through [result]'s source maps. Null for a line
/// that is not a diagnostic.
DvAnalyzerLine? dvMapAnalyzerLine(String line, DvProjectResult result) {
  final parts = line.split('|');
  if (parts.length < 8) return null;
  final lineNumber = int.tryParse(parts[4]);
  final column = int.tryParse(parts[5]);
  if (lineNumber == null || column == null) return null;
  final severity = parts[0].toLowerCase();
  final code = parts[2].toLowerCase();
  final path = parts[3];
  final message = parts.sublist(7).join('|');
  for (final file in result.files) {
    if (!p.equals(file.dartPath, path)) continue;
    final dartLines = file.dart.split('\n');
    var offset = 0;
    for (var i = 0; i < lineNumber - 1 && i < dartLines.length; i++) {
      offset += dartLines[i].length + 1;
    }
    offset += column - 1;
    final dvOffset = file.map.toSource(offset);
    final (dvLine, dvColumn) = dvLineAndColumn(file.lowered.source, dvOffset);
    return DvAnalyzerLine(
      severity: severity,
      code: code,
      path: file.dvPath,
      line: dvLine,
      column: dvColumn,
      message: message,
    );
  }
  return DvAnalyzerLine(
    severity: severity,
    code: code,
    path: path,
    line: lineNumber,
    column: column,
    message: message,
  );
}

/// Builds the project's `.dv` files, runs `dart analyze`, and prints every
/// diagnostic with generated files replaced by their `.dv` lines. Returns
/// the exit code: non-zero when there is any error.
Future<int> runDvAnalyze(String root, {required StringSink out}) async {
  final result = await buildDvProject(root);
  _printDiagnostics(root, result, out);
  final sdk = dvDartSdkPath();
  final dart = sdk == null
      ? 'dart'
      : p.join(sdk, 'bin', Platform.isWindows ? 'dart.exe' : 'dart');
  final analyze = await Process.run(dart, [
    'analyze',
    '--format=machine',
    root,
  ], workingDirectory: root);
  var errors = result.errors.length;
  var issues = result.diagnostics.length;
  for (final line in '${analyze.stderr}\n${analyze.stdout}'.split('\n')) {
    final mapped = dvMapAnalyzerLine(line.trim(), result);
    if (mapped == null) continue;
    issues++;
    if (mapped.severity == 'error') errors++;
    out.writeln(
      '${mapped.severity} - ${p.relative(mapped.path, from: root)}:'
      '${mapped.line}:${mapped.column} - ${mapped.message} - ${mapped.code}',
    );
  }
  out.writeln(issues == 0 ? 'No issues found!' : '$issues issue(s) found.');
  if (errors > 0) return 3;
  return result.errors.isEmpty && analyze.exitCode == 0 ? 0 : 1;
}
