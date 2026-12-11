/// Publishes the Dartvel Flatpak repository (https://flatpak.dartvel.dev).
///
///     dart tool/ci/flatpak_repository.dart --repo dist/packages/flatpak/repo \
///         --repo-file dist/packages/flatpak/dartvel.flatpakrepo --root /srv/flatpak.dartvel.dev
///
/// The input is what the release build (`dartvel build linux --format flatpak`
/// with the signing key, docs/packaging/flatpak.md) wrote: an ostree repository
/// whose summary is signed by the release key, and the `dartvel.flatpakrepo`
/// file that carries the public key. ostree objects are content-addressed, so
/// the new repository is merged over the live one: the live objects are carried
/// into staging as hard links and the new files replace same-named ones (the
/// summary, its signature, the refs, the config), which gives clients the old
/// and the new commits until the swap and the new ones after it, never a mix.
/// The state is verified for completeness and for the key in the `.flatpakrepo`
/// file, then swapped in atomically (see repo_publish.dart).
///
/// ostree's `summary.sig` is a GVariant, not a gpg detached signature, so gpg
/// cannot verify it here: that check is `flatpak remote-add` plus an install in
/// a Flatpak-capable container, which this tool does not do.
///
///     --repo <dir>        the ostree repository to publish (required)
///     --repo-file <file>  dartvel.flatpakrepo (required)
///     --root <dir>        site root (default /srv/flatpak.dartvel.dev)
///     --host <url>        public address (default https://flatpak.dartvel.dev)
library;

import 'dart:convert';
import 'dart:io';

import 'repo_publish.dart';

/// The key a `.flatpakrepo` file carries (`GPGKey=` is base64 of the binary
/// key), or null when it names none.
List<int>? repoFileKey(String text) {
  final String? encoded = RegExp(r'^GPGKey=(\S+)$', multiLine: true).firstMatch(text)?.group(1);
  if (encoded == null) return null;
  try {
    return base64.decode(encoded);
  } on FormatException {
    return null;
  }
}

/// What an ostree repository is missing, given the paths found in it
/// (`config`, `summary`, `summary.sig`, `refs/heads` or `refs/mirrors`, `objects`).
List<String> repoProblems(Set<String> found) => <String>[
      if (!found.contains('config')) 'no config',
      if (!found.contains('objects')) 'no objects directory',
      if (!found.contains('summary')) 'no summary',
      if (!found.contains('summary.sig')) 'the summary is not signed (no summary.sig)',
      if (!found.any((String p) => p.startsWith('refs'))) 'no refs',
    ];

/// What is wrong with a `.flatpakrepo` file: it must point at [expectedUrl] and
/// carry exactly [publicKey], or a user would add a remote that trusts another key.
List<String> repoFileProblems(String text, {required String expectedUrl, required List<int> publicKey}) {
  final List<String> problems = <String>[];
  if (!RegExp('^Url=${RegExp.escape(expectedUrl)}\$', multiLine: true).hasMatch(text)) {
    problems.add('Url is not $expectedUrl');
  }
  final List<int>? key = repoFileKey(text);
  if (key == null) {
    problems.add('no GPGKey');
  } else if (base64.encode(key) != base64.encode(publicKey)) {
    problems.add('GPGKey is not the release key');
  }
  return problems;
}

Future<void> main(List<String> arguments) async => exitCode = await _run(arguments);

Future<int> _run(List<String> arguments) async {
  String? repo;
  String? repoFile;
  String root = '/srv/flatpak.dartvel.dev';
  String host = 'https://flatpak.dartvel.dev';
  for (int i = 0; i < arguments.length; i++) {
    switch (arguments[i]) {
      case '--repo':
        repo = arguments[++i];
      case '--repo-file':
        repoFile = arguments[++i];
      case '--root':
        root = arguments[++i];
      case '--host':
        host = arguments[++i];
      default:
        stderr.writeln('unknown argument ${arguments[i]}');
        return 64;
    }
  }
  if (repo == null || repoFile == null) {
    stderr.writeln('usage: flatpak_repository.dart --repo <dir> --repo-file <file> [--root <dir>] [--host <url>]');
    return 64;
  }
  final Directory staging = dvStageRepository(root, pid: pid, carry: <String>['repo']);
  try {
    // The new repository merged over the carried one; `--remove-destination`
    // replaces a same-named file with a new inode, so the live files are never rewritten.
    Directory('${staging.path}/repo').createSync(recursive: true);
    final ProcessResult merge = Process.runSync('cp', <String>['-a', '--remove-destination', '$repo/.', '${staging.path}/repo/']);
    if (merge.exitCode != 0) throw StateError('could not merge the repository: ${merge.stderr}');

    final ProcessResult exported = Process.runSync('gpg', <String>['--homedir', dvGnupgHome(), '--export', dvRepositoryKeyFingerprint], stdoutEncoding: null);
    final List<int> publicKey = exported.stdout as List<int>;
    final ProcessResult armored = Process.runSync('gpg', <String>['--homedir', dvGnupgHome(), '--armor', '--export', dvRepositoryKeyFingerprint], stdoutEncoding: null);
    dvWriteReplacing('${staging.path}/dartvel.asc', armored.stdout as List<int>);
    final String text = File(repoFile).readAsStringSync();
    final List<String> fileProblems = repoFileProblems(text, expectedUrl: '$host/repo/', publicKey: publicKey);
    if (fileProblems.isNotEmpty) throw StateError('$repoFile: ${fileProblems.join('; ')}');
    dvWriteReplacing('${staging.path}/dartvel.flatpakrepo', utf8.encode(text));

    final Set<String> found = <String>{
      for (final FileSystemEntity entity in Directory('${staging.path}/repo').listSync())
        entity.uri.pathSegments.where((String s) => s.isNotEmpty).last,
      if (Directory('${staging.path}/repo/refs').existsSync())
        for (final FileSystemEntity entity in Directory('${staging.path}/repo/refs').listSync()) 'refs/${entity.uri.pathSegments.where((String s) => s.isNotEmpty).last}',
    };
    final List<String> problems = repoProblems(found);
    if (problems.isNotEmpty) throw StateError('the repository is incomplete: ${problems.join('; ')}');
    stdout.writeln('published ${dvPublishRepository(staging, root)}');
    stdout.writeln('users run: flatpak remote-add --if-not-exists dartvel $host/dartvel.flatpakrepo');
    return 0;
  } on Object catch (error) {
    dvDiscardStaging(staging);
    stderr.writeln('flatpak repository not published: $error');
    return 1;
  }
}
