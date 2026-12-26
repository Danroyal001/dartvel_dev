@DVCommand.group(name: 'store', description: 'Answers the app stores ask for, from the project.')
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart' show UsageException;
import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../store/data_safety.dart';
import 'dv_command_adapter.dart';

/// Reads `pubspec.yaml` under [root] as plain maps.
Map<Object?, Object?> _readPubspec(String root) {
  final File file = File(p.join(root, 'pubspec.yaml'));
  if (!file.existsSync()) {
    throw UsageException('No pubspec.yaml in $root.', '');
  }
  final Object? doc = loadYaml(file.readAsStringSync());
  return doc is Map ? doc : const <Object?, Object?>{};
}

DVDataSafetyReport _reportFor(String root) {
  try {
    return dvDataSafetyFor(DVDataSafetyInputs.fromPubspec(_readPubspec(root)));
  } on ArgumentError catch (error) {
    throw UsageException('pubspec.yaml: ${error.message}', '');
  }
}

/// Writes `data-safety.csv` and `data-safety-worksheet.md` into [directory]
/// and returns their paths. What `dartvel build android --format aab` runs
/// beside the bundle it makes.
List<String> dvWriteDataSafetyFiles({
  required String root,
  required String directory,
  String? template,
  bool unverifiedIds = false,
}) {
  final DVDataSafetyReport report = _reportFor(root);
  Directory(directory).createSync(recursive: true);
  final File csv = File(p.join(directory, 'data-safety.csv'))
    ..writeAsStringSync(report.toCsv(template: template, unverifiedIds: unverifiedIds));
  final File sheet = File(p.join(directory, 'data-safety-worksheet.md'))
    ..writeAsStringSync(report.toWorksheet(template: template, unverifiedIds: unverifiedIds));
  return <String>[csv.path, sheet.path];
}

/// `dartvel store ...`: what the app stores ask of a project.
/// `dartvel store`, registered from the generated table. [root] is the
/// project (the working directory when null) and [out] receives each line
/// printed (stdout when null); tests pass their own.
class StoreCommand extends DVCommandGroupAdapter {
  StoreCommand({String? root, void Function(String line)? out})
    : super.generated(
        'store',
        presets: <String, Object>{if (root != null) 'root': root, if (out != null) 'print-line': out},
      );
}

@DVCommand(
  name: 'store data-safety',
  description:
      "Play Console Data safety answers (import CSV) from the project's "
      'declarations. What cannot be derived is listed as TODO, never guessed.',
)
// ignore: unused_element -- read by the generator, never called here.
void _storeDataSafety({
  @DVCommand.option(allowed: <String>['csv', 'json', 'worksheet'], help: 'What to print when --out is not given.')
  String format = 'csv',
  @DVCommand.option(help: 'Write data-safety.csv and data-safety-worksheet.md here.') String? out,
  @DVCommand.option(
    help:
        "The CSV exported from Play Console's Data safety page. Its "
        'identifiers are used for every data type it lists.',
  )
  String? template,
  @DVCommand.option(
    negatable: false,
    help:
        'Also write rows under identifiers Google does not publish '
        '(recalled from the Console template). The Console shows an '
        'error for any it does not know; check the import preview.',
  )
  bool unverifiedIds = false,
  @DVCommand.option(fromHost: true) String? root,
  @DVCommand.option(fromHost: true) void Function(String line)? printLine,
}) => dvStoreDataSafety(
  root: root ?? Directory.current.path,
  out: printLine ?? stdout.writeln,
  format: format,
  directory: out,
  templatePath: template,
  unverified: unverifiedIds,
);

/// The body of `dartvel store data-safety`.
void dvStoreDataSafety({
  required String root,
  required void Function(String line) out,
  required String format,
  String? directory,
  String? templatePath,
  required bool unverified,
}) {
  String? template;
  if (templatePath != null) {
    final File file = File(templatePath);
    if (!file.existsSync()) {
      throw DVCommandUsageError('No template at $templatePath.', withDescription: true);
    }
    template = file.readAsStringSync();
  }
  if (directory != null) {
    for (final String path in dvWriteDataSafetyFiles(
      root: root,
      directory: directory,
      template: template,
      unverifiedIds: unverified,
    )) {
      out('Wrote $path');
    }
    return;
  }
  final DVDataSafetyReport report = _reportFor(root);
  switch (format) {
    case 'json':
      out(const JsonEncoder.withIndent('  ').convert(report.toJson()));
    case 'worksheet':
      out(report.toWorksheet(template: template, unverifiedIds: unverified));
    default:
      out(report.toCsv(template: template, unverifiedIds: unverified).trimRight());
  }
}
