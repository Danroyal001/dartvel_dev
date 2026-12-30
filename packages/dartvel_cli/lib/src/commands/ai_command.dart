@DVCommand.group(name: 'ai', description: 'Use AI on your project: export context, check setup, generate code.')
library;

import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:path/path.dart' as p;

import '../utils/logger.dart';
import 'dv_command_adapter.dart';

/// `dartvel ai`: its subcommands are @DVCommand functions, registered from the
/// generated table.
///
/// [root] is the project; null reads the working directory when the command
/// runs. A test passes its own, because that directory is one value shared
/// by every suite in the process.
class AiCommand extends Command<void> {
  AiCommand({String? root}) {
    addSubcommand(AiContextSubcommand(root: root));
    addSubcommand(AiDoctorSubcommand(root: root));
    addSubcommand(AiGenerateSubcommand(root: root));
  }

  @override
  final String name = 'ai';
  @override
  final String description = 'Use AI on your project: export context, check setup, generate code.';
}

Map<String, Object> _root(String? root) => <String, Object>{if (root != null) 'root': root};

/// `dartvel ai context`, registered from the generated table.
class AiContextSubcommand extends DVCommandAdapter {
  AiContextSubcommand({String? root}) : super(dvGeneratedCommand('ai context'), presets: _root(root));
}

/// `dartvel ai doctor`, registered from the generated table.
class AiDoctorSubcommand extends DVCommandAdapter {
  AiDoctorSubcommand({String? root}) : super(dvGeneratedCommand('ai doctor'), presets: _root(root));
}

/// `dartvel ai generate`, registered from the generated table.
class AiGenerateSubcommand extends DVCommandAdapter {
  AiGenerateSubcommand({String? root}) : super(dvGeneratedCommand('ai generate'), presets: _root(root));
}

@DVCommand(name: 'ai context', description: 'Export the codebase context to markdown for AI tools.')
// ignore: unused_element -- read by the generator, never called here.
void _aiContext({@DVCommand.option(fromHost: true) String? root}) => dvAiContext(root ?? Directory.current.path);

/// `dartvel ai context`.
void dvAiContext(String root) {
  final context = buildAiProjectContext(root);
  final output = aiContextFile(root);
  output.parent.createSync(recursive: true);
  output.writeAsStringSync(context);
  Logger.log('Context export saved to: ${p.relative(output.path, from: root)}');
}

@DVCommand(name: 'ai doctor', description: 'Diagnose and automatically resolve configuration issues using AI.')
// ignore: unused_element -- read by the generator, never called here.
void _aiDoctor({@DVCommand.option(fromHost: true) String? root}) => dvAiDoctor(root ?? Directory.current.path);

/// `dartvel ai doctor`.
void dvAiDoctor(String root) {
  Logger.log('Running AI Diagnostic Doctor...');
  final diagnostics = inspectAiProject(root);
  for (final message in diagnostics.messages) {
    Logger.log(message, isError: message.startsWith('[error]'));
  }
  if (diagnostics.hasErrors) {
    exitCode = 1;
    return;
  }
  Logger.log('AI Doctor scan completed successfully.');
}

@DVCommand(
  name: 'ai generate',
  description: 'Generate features, models, or views from a natural language prompt.',
  invocation: 'dartvel ai generate [arguments]',
)
// ignore: unused_element -- read by the generator, never called here.
void _aiGenerate(List<String> prompt, {@DVCommand.option(fromHost: true) String? root}) =>
    dvAiGenerate(prompt, root ?? Directory.current.path);

/// `dartvel ai generate "<prompt>"`.
void dvAiGenerate(List<String> words, String root) {
  if (words.isEmpty) {
    Logger.log('Usage: dartvel ai generate "<prompt>"');
    exitCode = 64;
    return;
  }
  final prompt = words.join(' ');
  if (!hasConfiguredAiProvider()) {
    Logger.log(
      'AI code generation requires an AI provider configuration. Set '
      'OPENAI_API_KEY or DARTVEL_AI_ENDPOINT before running this command.',
      isError: true,
    );
    exitCode = 78;
    return;
  }
  final request = aiGenerateRequestFile(root);
  request.parent.createSync(recursive: true);
  request.writeAsStringSync('${prompt.trim()}\n');
  Logger.log(
    'AI generation request recorded at '
    '${p.relative(request.path, from: root)}.',
  );
}

class AiDiagnostics {
  const AiDiagnostics({required this.messages});

  final List<String> messages;

  bool get hasErrors =>
      messages.any((message) => message.startsWith('[error]'));
}

File aiContextFile(String root) =>
    File(p.join(root, '.dartvel', 'ai_context.md'));

File aiGenerateRequestFile(String root) =>
    File(p.join(root, '.dartvel', 'ai_generate_request.txt'));

String buildAiProjectContext(String root) {
  final buffer = StringBuffer()
    ..writeln('# Dartvel AI Project Context')
    ..writeln()
    ..writeln('Generated from `${p.basename(root)}`.')
    ..writeln()
    ..writeln('## Files');
  final files = discoverAiContextFiles(root);
  if (files.isEmpty) {
    buffer.writeln('- No Dartvel source files found.');
  } else {
    for (final file in files) {
      buffer.writeln(
          '- `${p.relative(file.path, from: root).replaceAll(r'\', '/')}`');
    }
  }
  buffer
    ..writeln()
    ..writeln('## Configuration')
    ..writeln(
        '- `pubspec.yaml`: ${File(p.join(root, 'pubspec.yaml')).existsSync() ? 'present' : 'missing'}')
    ..writeln(
        '- `NEW_SPEC.md`: ${File(p.join(root, 'NEW_SPEC.md')).existsSync() ? 'present' : 'missing'}');
  return buffer.toString();
}

List<File> discoverAiContextFiles(String root) {
  final files = <File>[];
  for (final directoryName in <String>['lib', 'test']) {
    final directory = Directory(p.join(root, directoryName));
    if (!directory.existsSync()) continue;
    for (final entity
        in directory.listSync(recursive: true, followLinks: false)) {
      if (entity is File && entity.path.endsWith('.dart')) files.add(entity);
    }
  }
  for (final fileName in <String>['NEW_SPEC.md', 'README.md', 'pubspec.yaml']) {
    final file = File(p.join(root, fileName));
    if (file.existsSync()) files.add(file);
  }
  files.sort((left, right) => left.path.compareTo(right.path));
  return List<File>.unmodifiable(files);
}

AiDiagnostics inspectAiProject(String root) {
  final messages = <String>[];
  final pubspec = File(p.join(root, 'pubspec.yaml'));
  if (pubspec.existsSync()) {
    messages.add('[ok] pubspec.yaml found');
  } else {
    messages.add('[error] pubspec.yaml is missing');
  }

  final lib = Directory(p.join(root, 'lib'));
  if (lib.existsSync()) {
    messages.add('[ok] lib directory found');
  } else {
    messages.add('[error] lib directory is missing');
  }

  final sourceFiles = discoverAiContextFiles(root);
  if (sourceFiles.any((file) => file.path.endsWith('.dart'))) {
    messages.add('[ok] Dart source files found');
  } else {
    messages.add('[error] no Dart source files found under lib or test');
  }

  if (hasConfiguredAiProvider()) {
    messages.add('[ok] AI provider environment is configured');
  } else {
    messages.add(
      '[warn] no AI provider environment detected; generation commands will not run',
    );
  }
  return AiDiagnostics(messages: List<String>.unmodifiable(messages));
}

bool hasConfiguredAiProvider() {
  final environment = Platform.environment;
  return (environment['OPENAI_API_KEY']?.trim().isNotEmpty ?? false) ||
      (environment['DARTVEL_AI_ENDPOINT']?.trim().isNotEmpty ?? false);
}
