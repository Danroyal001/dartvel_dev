@DVCommand.group(
  name: 'artifact',
  description: 'Split a large build artifact into committable chunks, or rejoin them.',
)
library;

import 'dart:io';

import 'package:dartvel_core/dartvel.dart' show DVCommand;
import 'package:dartvel_core/framework.dart' show DVCommandUsageError;

import '../utils/chunked_artifact.dart';
import '../utils/logger.dart';
import 'dv_command_adapter.dart';

/// `dartvel artifact split|join` — moving large binaries through a repository.
///
/// A Flutter engine or an embedder library does not fit in git: GitHub hard-
/// blocks anything over 100 MB, and Git LFS gives 1 GB free, which two engine
/// builds exhaust. CI splits the artifact into committable chunks; this puts
/// them back together where they are used.
class ArtifactCommand extends DVCommandGroupAdapter {
  ArtifactCommand() : super.generated('artifact');
}

@DVCommand(
  name: 'artifact split',
  description: 'Split a file into chunks plus a manifest, for committing.',
  invocation: 'dartvel artifact split <file> --out <dir>',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _artifactSplit(
  List<String> rest, {
  @DVCommand.option(abbr: 'o', help: 'Directory to write the chunks and manifest into.') String out = '.',
  // The literal is defaultChunkSize (90 MiB), which help shows as the default.
  @DVCommand.option(help: 'Bytes per chunk. The default is under GitHub\'s 100 MB hard block.')
  String chunkSize = '94371840',
}) =>
    dvArtifactSplit(rest, out: out, chunkSize: chunkSize);

/// The body of `dartvel artifact split`.
Future<void> dvArtifactSplit(List<String> rest, {required String out, required String chunkSize}) async {
  const String invocation = 'dartvel artifact split <file> --out <dir>';
  if (rest.length != 1) {
    throw DVCommandUsageError('Pass exactly one file to split.', usage: invocation);
  }
  final size = int.tryParse(chunkSize);
  if (size == null || size <= 0) {
    throw DVCommandUsageError('chunk-size must be a positive number of bytes.', usage: invocation);
  }

  final into = Directory(out);
  final manifest = splitArtifact(File(rest.single), into: into, chunkSize: size);
  File('${into.path}/${manifest.name}.manifest.json').writeAsStringSync(manifest.toJson());

  Logger.log('Split ${manifest.name} (${manifest.totalBytes} bytes) into '
      '${manifest.parts.length} chunk(s) in ${into.path}');
  Logger.log('  sha256 ${manifest.sha256}');
}

@DVCommand(
  name: 'artifact join',
  description: 'Rebuild a file from its chunks and manifest.',
  invocation: 'dartvel artifact join <manifest.json> --out <file>',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _artifactJoin(
  List<String> rest, {
  @DVCommand.option(
    abbr: 'o',
    help: 'Where to write the rebuilt file. Defaults to the manifest\'s '
        'own name, beside it.',
  )
  String? out,
}) =>
    dvArtifactJoin(rest, out: out);

/// The body of `dartvel artifact join`.
Future<void> dvArtifactJoin(List<String> rest, {String? out}) async {
  const String invocation = 'dartvel artifact join <manifest.json> --out <file>';
  if (rest.length != 1) {
    throw DVCommandUsageError('Pass exactly one manifest.', usage: invocation);
  }
  final manifestFile = File(rest.single);
  if (!manifestFile.existsSync()) {
    throw DVCommandUsageError('No such manifest: ${rest.single}', usage: invocation);
  }

  final manifest = ArtifactManifest.fromJson(manifestFile.readAsStringSync());
  final from = manifestFile.parent;
  final target = File(out ?? '${from.path}/${manifest.name}');

  // Any failure throws rather than writing a plausible-looking binary; see
  // chunked_artifact.dart for why that matters more than usual here.
  joinArtifact(manifest, from: from, into: target);
  Logger.log('Rebuilt ${target.path} '
      '(${manifest.totalBytes} bytes, sha256 verified)');
}
