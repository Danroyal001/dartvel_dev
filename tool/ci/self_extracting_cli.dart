// Packs a `dart build cli` bundle (bin/dartvel and lib/*.so) into the one-file
// release asset: a small shell launcher followed by the bundle as a gzipped tar.
//
//   dart tool/ci/self_extracting_cli.dart <version> <amd64|arm64> <bundle-dir> <output-file>
//
// The launcher unpacks the bundle once into
// ${XDG_CACHE_HOME:-~/.cache}/dartvel/cli/<version>-<arch>-<digest>, where the
// digest is the first twelve hex digits of the SHA-256 of the archive, and then
// runs bin/dartvel from there. tool/ci/package_cli.dart reads these files back
// (it looks for the `tail -n +N "$0"` line), so the header's line count and that
// line must stay together.
//
// Nothing here knows the architecture of the bundle; the caller checks that
// bin/dartvel and the libraries really are the architecture named (docs/releasing.md).
import 'dart:convert';
import 'dart:io';


void main(List<String> args) {
  if (args.length != 4 || !<String>['amd64', 'arm64'].contains(args[1])) {
    stderr.writeln('usage: dart tool/ci/self_extracting_cli.dart <version> <amd64|arm64> <bundle-dir> <output-file>');
    exit(2);
  }
  final String version = args[0];
  final String arch = args[1];
  final Directory bundle = Directory(args[2]);
  for (final String needed in <String>['bin/dartvel', 'lib']) {
    if (FileSystemEntity.typeSync('${bundle.path}/$needed') == FileSystemEntityType.notFound) {
      stderr.writeln('${bundle.path}/$needed is missing: not a dart build cli bundle');
      exit(1);
    }
  }
  final String archive = '${args[3]}.tar.gz';
  final ProcessResult tar = Process.runSync('tar', <String>[
    '-czf', archive, '-C', bundle.path, '--owner=0', '--group=0', '--numeric-owner', '.',
  ]);
  if (tar.exitCode != 0) {
    stderr.writeln('tar failed: ${tar.stderr}');
    exit(1);
  }
  final List<int> payload = File(archive).readAsBytesSync();
  final ProcessResult sum = Process.runSync('sha256sum', <String>[archive]);
  final String digest = (sum.stdout as String).substring(0, 12);
  final String name = '$version-$arch-$digest';
  final String header = '#!/bin/sh\n'
      '# Dartvel CLI $version for linux-$arch.\n'
      '# Dart 3.14 builds a command-line app that uses build hooks as a small launcher\n'
      '# (bin/dartvel) and libraries beside it (lib/). This file carries that bundle\n'
      '# and unpacks it once, into \${XDG_CACHE_HOME:-~/.cache}/dartvel/cli/$name.\n'
      'set -e\n'
      'dir="\${XDG_CACHE_HOME:-\$HOME/.cache}/dartvel/cli/$name"\n'
      'if [ ! -x "\$dir/bin/dartvel" ]; then\n'
      '  tmp="\$dir.partial.\$\$"\n'
      '  rm -rf "\$tmp"; mkdir -p "\$tmp"\n'
      '  tail -n +15 "\$0" | tar -xzf - -C "\$tmp"\n'
      '  rm -rf "\$dir"; mv "\$tmp" "\$dir"\n'
      'fi\n'
      'exec "\$dir/bin/dartvel" "\$@"\n';
  final int lines = '\n'.allMatches(header).length;
  if (lines != 14) {
    stderr.writeln('header has $lines lines; the launcher says tail -n +15');
    exit(1);
  }
  final File out = File(args[3]);
  out.writeAsBytesSync(<int>[...utf8.encode(header), ...payload]);
  Process.runSync('chmod', <String>['+x', out.path]);
  File(archive).deleteSync();
  stdout.writeln('${out.path}: $name');
}
