/// The tarball writer: `dartvel build linux --format tarball`.
///
/// The universal fallback for a distribution no other format reaches:
/// `<name>-<version>-linux-<arch>.tar.gz` holding the files as they install
/// under a prefix (`payload/bin`, `payload/lib`, `payload/share`), an
/// `install.sh` that copies them there and an `uninstall.sh` that removes
/// exactly what was copied. A `SHA256SUMS` file is written beside it.
///
/// Imports only `dart:` libraries.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'archive.dart';
import 'package_model.dart';

/// `<name>-<version>-linux-<uname -m>.tar.gz`.
String dvTarballName(DVPackageSpec spec) => '${spec.name}-${spec.version}-linux-${spec.arch.rpm}.tar.gz';

/// The directory every file in the archive sits in.
String dvTarballRoot(DVPackageSpec spec) => '${spec.name}-${spec.version}-linux-${spec.arch.rpm}';

/// Writes the archive and updates `SHA256SUMS` in [outputDirectory]; returns the archive path.
String dvWriteTarball(DVPackageSpec spec, String outputDirectory) {
  final int epoch = spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final String top = dvTarballRoot(spec);
  final List<DVPackageEntry> payload = _payload(spec);
  final List<DVPackageEntry> entries = <DVPackageEntry>[
    DVPackageEntry.directory('/$top'),
    DVPackageEntry.generated('/$top/install.sh', utf8.encode(dvTarballInstallScript(spec.name)), mode: 493),
    DVPackageEntry.generated('/$top/uninstall.sh', utf8.encode(dvTarballUninstallScript(spec.name)), mode: 493),
    DVPackageEntry.generated('/$top/LICENSE', utf8.encode(_license(spec))),
    DVPackageEntry.generated('/$top/README', utf8.encode(_readme(spec))),
    DVPackageEntry.directory('/$top/payload'),
    for (final DVPackageEntry entry in payload) _moved(entry, '/$top/payload'),
  ];
  final Directory directory = Directory(outputDirectory)..createSync(recursive: true);
  final String path = '${directory.path}/${dvTarballName(spec)}';
  final List<int> bytes = dvTarGz(entries, epoch: epoch, dotPrefix: false);
  File(path).writeAsBytesSync(bytes);
  _updateSums(directory.path, dvTarballName(spec), dvSha256Hex(bytes));
  return path;
}

DVPackageEntry _moved(DVPackageEntry entry, String root) {
  final String path = '$root${entry.path}';
  return switch (entry.kind) {
    DVEntryKind.directory => DVPackageEntry.directory(path, mode: entry.mode),
    DVEntryKind.symlink => DVPackageEntry.symlink(path, entry.linkTarget!),
    DVEntryKind.file when entry.bytes != null => DVPackageEntry.generated(path, entry.bytes!, mode: entry.mode),
    DVEntryKind.file => DVPackageEntry.file(path, source: entry.source!, mode: entry.mode),
  };
}

/// The spec's entries relative to `/usr`, with every parent directory present
/// and absolute links inside `/usr` made relative.
List<DVPackageEntry> _payload(DVPackageSpec spec) {
  final Map<String, DVPackageEntry> byPath = <String, DVPackageEntry>{};
  for (final DVPackageEntry entry in spec.entries) {
    if (entry.path == '/usr') continue;
    if (!entry.path.startsWith('/usr/')) {
      throw FormatException(
        '${entry.path} is outside /usr, and a tarball installs under one prefix. '
        'Put the file under /usr (share/, lib/ or bin/), or use a format that installs system files (deb, rpm).',
      );
    }
    final String relative = entry.path.substring(4); // keeps the leading slash
    final DVPackageEntry moved = switch (entry.kind) {
      DVEntryKind.directory => DVPackageEntry.directory(relative, mode: entry.mode),
      DVEntryKind.symlink => DVPackageEntry.symlink(relative, _relativeLink(relative, entry.linkTarget!)),
      DVEntryKind.file when entry.bytes != null => DVPackageEntry.generated(relative, entry.bytes!, mode: entry.mode),
      DVEntryKind.file => DVPackageEntry.file(relative, source: entry.source!, mode: entry.mode),
    };
    byPath[relative] = moved;
    // Parents first, so an archive of a bare file list still extracts.
    final List<String> parts = relative.split('/')..removeAt(0);
    String parent = '';
    for (int i = 0; i < parts.length - 1; i++) {
      parent = '$parent/${parts[i]}';
      byPath.putIfAbsent(parent, () => DVPackageEntry.directory(parent));
    }
  }
  final List<String> order = byPath.keys.toList()..sort();
  return <DVPackageEntry>[for (final String path in order) byPath[path]!];
}

/// A link written as `/usr/lib/x/run` in a package is `../lib/x/run` from
/// `/bin/links` once the prefix moves; a relative target is kept as written.
String _relativeLink(String linkPath, String target) {
  if (!target.startsWith('/usr/')) {
    if (target.startsWith('/')) {
      throw FormatException('$linkPath points at $target, outside /usr, which does not exist under another prefix.');
    }
    return target;
  }
  final List<String> from = linkPath.split('/').where((String s) => s.isNotEmpty).toList()..removeLast();
  final List<String> to = target.substring(4).split('/').where((String s) => s.isNotEmpty).toList();
  int common = 0;
  while (common < from.length && common < to.length - 1 && from[common] == to[common]) {
    common++;
  }
  return <String>[...List<String>.filled(from.length - common, '..'), ...to.sublist(common)].join('/');
}

String _license(DVPackageSpec spec) {
  for (final DVPackageEntry entry in spec.entries) {
    if (entry.kind == DVEntryKind.file &&
        (entry.path == '/usr/share/doc/${spec.name}/copyright' || entry.path.startsWith('/usr/share/licenses/${spec.name}/'))) {
      final String text = utf8.decode(entry.read(), allowMalformed: true);
      if (text.trim().isNotEmpty) return text;
    }
  }
  return '${spec.name} is licensed under ${spec.license ?? 'the terms its authors published'}.'
      '${spec.homepage == null ? '' : '\nSee ${spec.homepage}.'}\n';
}

String _readme(DVPackageSpec spec) => '''
${spec.name} ${spec.version} for Linux (${spec.arch.rpm})

${spec.summary}

Install under ~/.local (no root needed):

    ./install.sh

Install system-wide:

    sudo PREFIX=/usr/local ./install.sh

Remove what was installed (reads the list install.sh recorded):

    ~/.local/share/${spec.name}/uninstall.sh

PREFIX chooses the folder (default: /usr/local as root, ~/.local otherwise) and
DESTDIR stages the files for a package build. Make sure PREFIX/bin is on your PATH.
${spec.homepage == null ? '' : '\n${spec.homepage}\n'}''';

void _updateSums(String directory, String name, String digest) {
  final File file = File('$directory/SHA256SUMS');
  final Map<String, String> lines = <String, String>{};
  if (file.existsSync()) {
    for (final String line in file.readAsLinesSync()) {
      final int gap = line.indexOf('  ');
      if (gap > 0) lines[line.substring(gap + 2)] = line.substring(0, gap);
    }
  }
  lines[name] = digest;
  final List<String> names = lines.keys.toList()..sort();
  file.writeAsStringSync(<String>[for (final String n in names) '${lines[n]}  $n\n'].join());
}

/// The installer inside the archive: POSIX sh, so it runs under dash and
/// busybox ash as well as bash.
String dvTarballInstallScript(String name) => _installTemplate.replaceAll('@NAME@', name);

/// The uninstaller; also copied next to the installed files.
String dvTarballUninstallScript(String name) => _uninstallTemplate.replaceAll('@NAME@', name);

const String _installTemplate = r'''#!/bin/sh
# Installs @NAME@ from this folder. PREFIX picks where (default /usr/local as
# root, ~/.local otherwise); DESTDIR stages the files for a package build.
set -eu

NAME='@NAME@'
here=$(cd "$(dirname "$0")" && pwd)
payload="$here/payload"

case "${1:-}" in
  --uninstall) shift; exec sh "$here/uninstall.sh" "$@" ;;
  -h|--help)
    echo "usage: [PREFIX=dir] [DESTDIR=dir] ./install.sh        install $NAME"
    echo "       ./install.sh --uninstall                       remove it"
    exit 0 ;;
  '') ;;
  *) echo "$NAME: unknown option $1" >&2; exit 2 ;;
esac

if [ -z "${PREFIX:-}" ]; then
  if [ "$(id -u)" = 0 ]; then PREFIX=/usr/local; else PREFIX="${HOME:?HOME is not set; give PREFIX}/.local"; fi
fi
DESTDIR=${DESTDIR:-}
target="$DESTDIR$PREFIX"

fail_prefix() {
  echo "$NAME: cannot write to $target. Set PREFIX to a folder you can write, or run as root for a system install." >&2
  exit 1
}
mkdir -p "$target" 2>/dev/null || fail_prefix
[ -w "$target" ] || fail_prefix

work=$(mktemp -d "${TMPDIR:-/tmp}/$NAME.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM

(cd "$payload" && find . ! -name . | sed 's|^\./||' | LC_ALL=C sort) > "$work/paths"

state="$target/share/$NAME"
: > "$work/dirs"
: > "$work/files"
# Folders this install creates are the only ones uninstall may remove. A
# folder an earlier install of this program created stays in that list.
if [ -f "$state/install-manifest" ]; then
  sed -n 's/^d //p' "$state/install-manifest" >> "$work/dirs"
fi
[ -d "$target/share" ] || echo share >> "$work/dirs"
[ -d "$state" ] || echo "share/$NAME" >> "$work/dirs"
while IFS= read -r rel; do
  if [ -d "$payload/$rel" ] && [ ! -L "$payload/$rel" ]; then
    [ -d "$target/$rel" ] || echo "$rel" >> "$work/dirs"
  else
    echo "$rel" >> "$work/files"
  fi
done < "$work/paths"
LC_ALL=C sort -u "$work/dirs" -o "$work/dirs"

while IFS= read -r rel; do
  [ -d "$target/$rel" ] || mkdir -m 755 -p "$target/$rel"
done < "$work/dirs"
# mkdir -p above made share/NAME as a parent when it was listed; make sure it exists either way.
mkdir -p "$state"

while IFS= read -r rel; do
  rm -f "$target/$rel"
  cp -pP "$payload/$rel" "$target/$rel"
done < "$work/files"

cp -p "$here/uninstall.sh" "$state/uninstall.sh"
chmod 755 "$state/uninstall.sh"
{
  while IFS= read -r rel; do echo "d $rel"; done < "$work/dirs"
  while IFS= read -r rel; do echo "f $rel"; done < "$work/files"
  echo "f share/$NAME/uninstall.sh"
  echo "f share/$NAME/install-manifest"
} > "$work/manifest"
cp "$work/manifest" "$state/install-manifest"

if [ -z "$DESTDIR" ]; then
  [ -d "$target/share/applications" ] && command -v update-desktop-database >/dev/null 2>&1 &&
    update-desktop-database -q "$target/share/applications" 2>/dev/null || true
  [ -d "$target/share/icons/hicolor" ] && command -v gtk-update-icon-cache >/dev/null 2>&1 &&
    gtk-update-icon-cache -q -t "$target/share/icons/hicolor" 2>/dev/null || true
fi

echo "$NAME installed under $target"
if [ -z "$DESTDIR" ] && [ -d "$target/bin" ]; then
  case ":$PATH:" in
    *":$target/bin:"*) ;;
    *) echo "Add $target/bin to your PATH, for example:  export PATH=\"$target/bin:\$PATH\"" ;;
  esac
fi
echo "Remove it later with: $state/uninstall.sh"
''';

const String _uninstallTemplate = r'''#!/bin/sh
# Removes what install.sh copied, using the list it recorded.
set -eu

NAME='@NAME@'
here=$(cd "$(dirname "$0")" && pwd)

if [ -f "$here/install-manifest" ]; then
  target=$(cd "$here/../.." && pwd)
else
  if [ -z "${PREFIX:-}" ]; then
    if [ "$(id -u)" = 0 ]; then PREFIX=/usr/local; else PREFIX="${HOME:?HOME is not set; give PREFIX}/.local"; fi
  fi
  target="${DESTDIR:-}$PREFIX"
fi
manifest="$target/share/$NAME/install-manifest"
if [ ! -f "$manifest" ]; then
  echo "$NAME: nothing to remove under $target (no $manifest)" >&2
  exit 1
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/$NAME.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
cp "$manifest" "$work/manifest"

sed -n 's/^f //p' "$work/manifest" | while IFS= read -r rel; do
  rm -f "$target/$rel"
done
# Deepest folders first; a folder that still holds somebody else's file stays.
sed -n 's/^d //p' "$work/manifest" | LC_ALL=C sort -r | while IFS= read -r rel; do
  rmdir "$target/$rel" 2>/dev/null || true
done
echo "$NAME removed from $target"
''';

/// SHA-256 of [message] as lowercase hex (FIPS 180-4), written out because
/// `dart:io` has no digests and this library imports nothing else.
String dvSha256Hex(List<int> message) {
  const List<int> k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];
  final List<int> h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  final int length = message.length;
  final int padded = ((length + 9 + 63) ~/ 64) * 64;
  final Uint8List data = Uint8List(padded)
    ..setRange(0, length, message)
    ..[length] = 0x80;
  final ByteData view = ByteData.sublistView(data);
  view.setUint32(padded - 8, (length * 8) ~/ 4294967296, Endian.big);
  view.setUint32(padded - 4, (length * 8) & 0xffffffff, Endian.big);
  int rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;
  final Uint32List w = Uint32List(64);
  for (int offset = 0; offset < padded; offset += 64) {
    for (int i = 0; i < 16; i++) {
      w[i] = view.getUint32(offset + i * 4, Endian.big);
    }
    for (int i = 16; i < 64; i++) {
      final int s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final int s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }
    int a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
    for (int i = 0; i < 64; i++) {
      final int s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final int ch = (e & f) ^ (~e & 0xffffffff & g);
      final int t1 = (hh + s1 + ch + k[i] + w[i]) & 0xffffffff;
      final int s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final int maj = (a & b) ^ (a & c) ^ (b & c);
      final int t2 = (s0 + maj) & 0xffffffff;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & 0xffffffff;
    }
    h[0] = (h[0] + a) & 0xffffffff;
    h[1] = (h[1] + b) & 0xffffffff;
    h[2] = (h[2] + c) & 0xffffffff;
    h[3] = (h[3] + d) & 0xffffffff;
    h[4] = (h[4] + e) & 0xffffffff;
    h[5] = (h[5] + f) & 0xffffffff;
    h[6] = (h[6] + g) & 0xffffffff;
    h[7] = (h[7] + hh) & 0xffffffff;
  }
  return h.map((int x) => x.toRadixString(16).padLeft(8, '0')).join();
}
