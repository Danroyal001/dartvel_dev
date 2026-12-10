/// The Nix writer: `dartvel build linux --format nix`.
///
/// Writes a flake and a derivation for the built application, plus the
/// payload they install: a gzip tar of the install tree (what every other
/// format installs too). The derivation patches the binaries for the Nix store
/// (`autoPatchelfHook`), so a glibc build runs on NixOS, which has no
/// `/lib64/ld-linux-x86-64.so.2`.
///
/// The directory is `<name>-<version>-nix/`:
///
///     flake.nix       packages.<system>.default, overlays.default
///     default.nix     the derivation (callPackage-able)
///     sources.json    per system: the payload file, its SRI hash and, once the
///                     payload is uploaded, its url
///     <name>-<version>-<system>.tar.gz   the payload (one per system)
///
/// Writing a second architecture into the same directory adds it and keeps the
/// first, so the release script writes x86_64 and aarch64 in turn. Nothing here
/// publishes: the release script copies the directory into the flake's own
/// repository (Danroyal001/dartvel-nix) and uploads the payloads.
///
/// Imports only `dart:` libraries.
library;

import 'dart:convert';
import 'dart:io';

import 'archive.dart';
import 'package_model.dart';

/// The Nix system name of [arch].
String dvNixSystem(DVLinuxArch arch) => switch (arch) {
  DVLinuxArch.x64 => 'x86_64-linux',
  DVLinuxArch.arm64 => 'aarch64-linux',
};

/// nixpkgs attribute for each shared library a binary may link. glibc's own
/// libraries need nothing: `autoPatchelfHook` finds them. A soname missing here
/// is refused rather than guessed, because the package would build and then
/// fail to start.
const Map<String, String> dvNixLibraryAttributes = <String, String>{
  'libgcc_s.so.1': 'stdenv.cc.cc.lib',
  'libstdc++.so.6': 'stdenv.cc.cc.lib',
  'libz.so.1': 'zlib',
  'libgtk-3.so.0': 'gtk3',
  'libgdk-3.so.0': 'gtk3',
  'libglib-2.0.so.0': 'glib',
  'libgobject-2.0.so.0': 'glib',
  'libgio-2.0.so.0': 'glib',
  'libgmodule-2.0.so.0': 'glib',
  'libcairo.so.2': 'cairo',
  'libpango-1.0.so.0': 'pango',
  'libpangocairo-1.0.so.0': 'pango',
  'libatk-1.0.so.0': 'atk',
  'libgdk_pixbuf-2.0.so.0': 'gdk-pixbuf',
  'libepoxy.so.0': 'libepoxy',
  'libX11.so.6': 'xorg.libX11',
  'libfontconfig.so.1': 'fontconfig',
  'libfreetype.so.6': 'freetype',
  'libharfbuzz.so.0': 'harfbuzz',
  'libsecret-1.so.0': 'libsecret',
  'libssl.so.3': 'openssl',
  'libcrypto.so.3': 'openssl',
  'libsqlite3.so.0': 'sqlite',
  'libasound.so.2': 'alsa-lib',
};

const Set<String> _glibcSonames = <String>{
  'libc.so.6',
  'libm.so.6',
  'libdl.so.2',
  'libpthread.so.0',
  'librt.so.1',
  'libutil.so.1',
  'libresolv.so.2',
  'ld-linux-x86-64.so.2',
  'ld-linux-aarch64.so.1',
};

/// The nixpkgs attributes [needs] asks for, sorted, each once.
List<String> dvNixLibraries(DVElfNeeds needs) {
  final Set<String> attributes = <String>{};
  for (final String soname in needs.sonames) {
    if (_glibcSonames.contains(soname)) continue;
    final String? attribute = dvNixLibraryAttributes[soname];
    if (attribute == null) {
      throw FormatException(
        '$soname is linked by the application and Dartvel does not know which nixpkgs attribute provides it. '
        'Bundle the library with the application, or add it to dvNixLibraryAttributes.',
      );
    }
    attributes.add(attribute);
  }
  return attributes.toList()..sort();
}

/// Where the archive starts in a launcher that unpacks itself at first run
/// (`tail -n +15 "$0" | tar -xzf -`), or null for any other file.
int? dvNixStubPayloadLine(String text) {
  final RegExpMatch? match = RegExp(r'tail -n \+(\d+) "\$0" \| tar -xzf -').firstMatch(text);
  return match == null ? null : int.parse(match[1]!);
}

/// SHA-256 of [message] as lower-case hex (FIPS 180-4). `dart:io` has no
/// digests and the packaging library imports nothing else.
String dvSha256Hex(List<int> message) => dvSha256(message).map((int b) => b.toRadixString(16).padLeft(2, '0')).join();

/// The SRI hash Nix pins a download with: `sha256-` and the base64 digest.
String dvNixSri(List<int> bytes) => 'sha256-${base64.encode(dvSha256(bytes))}';

/// SHA-256 digest bytes of [message].
List<int> dvSha256(List<int> message) {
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
  const int mask = 0xffffffff;
  int rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & mask;
  final int bitLength = message.length * 8;
  final List<int> padded = <int>[...message, 0x80];
  while (padded.length % 64 != 56) {
    padded.add(0);
  }
  for (int i = 7; i >= 0; i--) {
    padded.add((bitLength >> (8 * i)) & 0xff);
  }
  final List<int> w = List<int>.filled(64, 0);
  for (int offset = 0; offset < padded.length; offset += 64) {
    for (int i = 0; i < 16; i++) {
      w[i] = (padded[offset + i * 4] << 24) |
          (padded[offset + i * 4 + 1] << 16) |
          (padded[offset + i * 4 + 2] << 8) |
          padded[offset + i * 4 + 3];
    }
    for (int i = 16; i < 64; i++) {
      final int s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final int s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & mask;
    }
    int a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
    for (int i = 0; i < 64; i++) {
      final int s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final int ch = (e & f) ^ (~e & mask & g);
      final int t1 = (hh + s1 + ch + k[i] + w[i]) & mask;
      final int s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final int maj = (a & b) ^ (a & c) ^ (b & c);
      final int t2 = (s0 + maj) & mask;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & mask;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & mask;
    }
    h[0] = (h[0] + a) & mask;
    h[1] = (h[1] + b) & mask;
    h[2] = (h[2] + c) & mask;
    h[3] = (h[3] + d) & mask;
    h[4] = (h[4] + e) & mask;
    h[5] = (h[5] + f) & mask;
    h[6] = (h[6] + g) & mask;
    h[7] = (h[7] + hh) & mask;
  }
  return <int>[
    for (final int word in h) ...<int>[(word >> 24) & 0xff, (word >> 16) & 0xff, (word >> 8) & 0xff, word & 0xff],
  ];
}

/// Writes (or updates) `<name>-<version>-nix/` under [outputDirectory] for
/// [spec]'s architecture and returns its path. [urlBase], when given, is where
/// the payload will be uploaded (`<urlBase>/<file>`); without it the flake reads
/// the payload from beside itself, which is what a local `nix build path:.` uses.
String dvWriteNix(DVPackageSpec spec, String outputDirectory, {String? urlBase}) {
  final int epoch = spec.sourceDateEpoch ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final Directory directory = Directory('$outputDirectory/${spec.name}-${spec.version}-nix')..createSync(recursive: true);
  final String system = dvNixSystem(spec.arch);
  final String file = '${spec.name}-${spec.version}-$system.tar.gz';

  final List<String> unpacked = _selfUnpacking(spec);
  final List<String> libraries = dvNixLibraries(spec.needs);
  for (final DVPackageEntry entry in spec.entries) {
    _checkPath(entry.path);
    if (entry.linkTarget != null) _checkPath(entry.linkTarget!);
  }

  final List<int> payload = dvTarGz(spec.entries, epoch: epoch);
  File('${directory.path}/$file').writeAsBytesSync(payload);

  final File sourcesFile = File('${directory.path}/sources.json');
  final Map<String, Object?> systems = <String, Object?>{};
  if (sourcesFile.existsSync()) {
    final Object? existing = jsonDecode(sourcesFile.readAsStringSync());
    if (existing is Map<String, Object?> && existing['version'] == spec.version && existing['systems'] is Map<String, Object?>) {
      systems.addAll(existing['systems']! as Map<String, Object?>);
    }
  }
  systems[system] = <String, Object?>{
    'file': file,
    'hash': dvNixSri(payload),
    if (urlBase != null) 'url': '${urlBase.replaceFirst(RegExp(r'/+$'), '')}/$file',
  };
  final List<String> sorted = systems.keys.toList()..sort();
  final Map<String, Object?> sources = <String, Object?>{
    'name': spec.name,
    'version': spec.version,
    'systems': <String, Object?>{for (final String key in sorted) key: systems[key]},
  };
  sourcesFile.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(sources)}\n');

  File('${directory.path}/default.nix').writeAsStringSync(_derivation(spec, libraries, unpacked, sorted));
  File('${directory.path}/flake.nix').writeAsStringSync(_flake(spec, sorted));
  return directory.path;
}

/// Install paths of files in [spec] that unpack an archive embedded in
/// themselves when first run, as `lines` for the derivation to do at build time.
List<String> _selfUnpacking(DVPackageSpec spec) {
  final List<String> lines = <String>[];
  for (final DVPackageEntry entry in spec.entries) {
    if (entry.kind != DVEntryKind.file || !entry.path.startsWith('/usr/bin/')) continue;
    final List<int> head = entry.read();
    if (head.length < 2 || head[0] != 0x23 || head[1] != 0x21) continue;
    final String text = utf8.decode(head.length > 4096 ? head.sublist(0, 4096) : head, allowMalformed: true);
    final int? line = dvNixStubPayloadLine(text);
    if (line == null) continue;
    final String name = entry.path.substring('/usr/bin/'.length);
    lines
      ..add('mkdir -p "\$out/lib/$name"')
      ..add('tail -n +$line usr/bin/$name | tar -xzf - -C "\$out/lib/$name"')
      ..add('rm -f "\$out/bin/$name"')
      ..add('ln -s "\$out/lib/$name/bin/$name" "\$out/bin/$name"');
  }
  return lines;
}

/// A path that goes into a Nix `''` string and a shell word. Anything with a
/// quote, a dollar or a space would end the string or start an expansion.
void _checkPath(String path) {
  if (!RegExp(r'^[A-Za-z0-9_./+@,:=-]+$').hasMatch(path)) {
    throw FormatException('"$path" has a character the Nix derivation cannot carry safely; rename the file.');
  }
}

String _mainProgram(DVPackageSpec spec) {
  final String? main = spec.mainExecutable;
  if (main == null) return spec.name;
  final String base = main.split('/').last;
  if (main.startsWith('/usr/bin/')) return base;
  for (final DVPackageEntry entry in spec.entries) {
    if (entry.kind == DVEntryKind.symlink && entry.path.startsWith('/usr/bin/') && (entry.linkTarget ?? '').endsWith('/$base')) {
      return entry.path.split('/').last;
    }
  }
  return spec.name;
}

String _nixString(String text) => '"${text.replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll(r'$', r'\$').replaceAll('\n', r'\n')}"';

String _derivation(DVPackageSpec spec, List<String> libraries, List<String> unpacked, List<String> systems) {
  final bool gui = spec.kind == DVPackageKind.gui;
  final Set<String> arguments = <String>{
    'lib',
    'stdenv',
    'fetchurl',
    'autoPatchelfHook',
    if (gui) 'wrapGAppsHook3',
    for (final String library in libraries)
      if (!library.startsWith('stdenv.')) library.split('.').first,
  };
  final List<String> sortedArguments = arguments.toList()..sort();
  final StringBuffer out = StringBuffer()
    ..writeln('# Written by `dartvel build linux --format nix`; rebuilt with every release.')
    ..writeln('{ ${sortedArguments.join(', ')} }:')
    ..writeln()
    ..writeln('let')
    ..writeln('  sources = builtins.fromJSON (builtins.readFile ./sources.json);')
    ..writeln('  system = stdenv.hostPlatform.system;')
    ..writeln('  source = sources.systems.\${system} or (throw "${spec.name} is not built for \${system}");')
    ..writeln('in')
    ..writeln('stdenv.mkDerivation {')
    ..writeln('  pname = ${_nixString(spec.name)};')
    ..writeln('  version = sources.version;')
    ..writeln()
    ..writeln('  src =')
    ..writeln('    if source ? url then')
    ..writeln('      fetchurl {')
    ..writeln('        url = source.url;')
    ..writeln('        hash = source.hash;')
    ..writeln('      }')
    ..writeln('    else')
    ..writeln('      ./. + "/\${source.file}";')
    ..writeln()
    ..writeln('  sourceRoot = ".";')
    ..writeln('  nativeBuildInputs = [ autoPatchelfHook${gui ? ' wrapGAppsHook3' : ''} ];')
    ..writeln('  buildInputs = [ ${libraries.join(' ')} ];')
    ..writeln('  dontConfigure = true;')
    ..writeln('  dontBuild = true;')
    ..writeln()
    ..writeln("  installPhase = ''")
    ..writeln('    runHook preInstall')
    ..writeln('    mkdir -p "\$out"')
    ..writeln('    cp -a --no-preserve=ownership usr/. "\$out/"');
  for (final String line in unpacked) {
    out.writeln('    $line');
  }
  out
    ..writeln('    runHook postInstall')
    ..writeln("  '';")
    ..writeln()
    ..writeln('  meta = {')
    ..writeln('    description = ${_nixString(spec.summary)};')
    ..writeln('    longDescription = ${_nixString(spec.description)};');
  if (spec.homepage != null) out.writeln('    homepage = ${_nixString(spec.homepage!)};');
  if (spec.license != null) {
    out
      ..writeln('    license = {')
      ..writeln('      shortName = ${_nixString(spec.license!)};')
      ..writeln('      fullName = ${_nixString(_licenseName(spec.license!))};')
      ..writeln('      url = "https://fsl.software";')
      ..writeln('      free = false;')
      ..writeln('    };');
  }
  out
    ..writeln('    mainProgram = ${_nixString(_mainProgram(spec))};')
    ..writeln('    platforms = [ ${systems.map(_nixString).join(' ')} ];')
    ..writeln('    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];')
    ..writeln('  };')
    ..writeln('}');
  return out.toString();
}

String _licenseName(String spdx) =>
    spdx == 'FSL-1.1-MIT' ? 'Functional Source License, Version 1.1, MIT Future License' : spdx;

String _flake(DVPackageSpec spec, List<String> systems) {
  final String name = _nixString(spec.name);
  return '''
# Written by `dartvel build linux --format nix`; rebuilt with every release.
{
  description = ${_nixString(spec.summary)};

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ ${systems.map(_nixString).join(' ')} ];
      # ${spec.name} is under a source-available licence that Nix counts as
      # unfree. Allowed here for this one package, so building it needs no
      # global allowUnfree.
      packagesFor = system: import nixpkgs {
        inherit system;
        config.allowUnfreePredicate = pkg: nixpkgs.lib.getName pkg == $name;
      };
      forAll = f: nixpkgs.lib.genAttrs systems (system: f (packagesFor system));
    in {
      packages = forAll (pkgs: {
        $name = pkgs.callPackage ./default.nix { };
        default = pkgs.callPackage ./default.nix { };
      });

      overlays.default = final: prev: {
        $name = final.callPackage ./default.nix { };
      };
    };
}
''';
}
