/// The pack a web-server binary carries its site in.
///
/// Every web file goes in under `web/`, and the admin dashboard, when the
/// build has one, under `admin/` with each file marked protected: the binary
/// serves the dashboard only through its grant check and never keeps it in
/// a cache shared between callers. Each file is kept the smallest way the
/// build can find, which is brotli at its highest level from the native
/// library the binary is about to embed (`dartvel.web.server.compression`
/// picks zstd, gzip or none instead). A format compressed already is kept as
/// it is.
///
/// Brotli at level 11 is slow -- the dartvel.dev site's 43 MB take about two
/// minutes on one core -- so files are encoded on several isolates at once,
/// and each encoding is kept under `.dart_tool/dartvel/asset_encodings`
/// by the hash of what it encodes: a rebuild that changed one file encodes
/// one file.
library;

import 'dart:ffi' show DynamicLibrary;
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:dartvel_core/binary_payload.dart';
import 'package:dartvel_shelf/native_codec.dart';
import 'package:path/path.dart' as p;

import 'admin_mount.dart';
import 'server_binary.dart' show dvServerWebFiles;
import 'docs_mount.dart';

/// How the build encodes a binary's files.
enum DVAssetCompression { brotli, zstd, gzip, none }

/// `dartvel.web.server.compression`: `brotli` (the default), `zstd`, `gzip`,
/// or `none` / `false`. Anything else is the default.
DVAssetCompression dvAssetCompression(Object? declared) => switch (declared) {
      'zstd' => DVAssetCompression.zstd,
      'gzip' => DVAssetCompression.gzip,
      'none' || false => DVAssetCompression.none,
      _ => DVAssetCompression.brotli,
    };

/// What [dvServerAssetPack] made.
final class DVServerAssetsResult {
  const DVServerAssetsResult({
    required this.pack,
    required this.encoded,
    required this.reused,
    required this.storedBytes,
    required this.distinctBytes,
    required this.rawBytes,
    required this.lines,
  });

  /// The pack's bytes.
  final Uint8List pack;

  /// How many files were encoded by this build.
  final int encoded;

  /// How many encodings were an earlier build's.
  final int reused;

  /// Every file as kept, counting a file carried twice twice.
  final int storedBytes;

  /// What the pack holds: a file carried twice counted once.
  final int distinctBytes;

  /// Every file as it is.
  final int rawBytes;

  /// What to tell the person building.
  final List<String> lines;
}

/// The pack for the files of [webRoot] and, when [admin] is enabled, the
/// dashboard in [adminRoot].
Future<DVServerAssetsResult> dvServerAssetPack({
  required String projectRoot,
  required String? webRoot,
  DVAdminMount? admin,
  String? adminRoot,
  DVDocsMount? docs,
  String? docsRoot,
  DVAssetCompression compression = DVAssetCompression.brotli,
  String? codecLibrary,
  Directory? encodingCache,
}) async {
  final List<(String, Uint8List, bool)> files = <(String, Uint8List, bool)>[
    if (webRoot != null && Directory(webRoot).existsSync())
      for (final MapEntry<String, List<int>> f in dvServerWebFiles(webRoot).entries)
        ('web/${f.key}', _bytes(f.value), false),
    if (admin != null && admin.enabled && adminRoot != null && Directory(adminRoot).existsSync())
      for (final FileSystemEntity f in Directory(adminRoot).listSync(recursive: true))
        if (f is File)
          ('admin/${p.relative(f.path, from: adminRoot).replaceAll(r'\', '/')}',
              f.readAsBytesSync(), true),
    if (docs != null && docs.enabled && docsRoot != null && Directory(docsRoot).existsSync())
      for (final FileSystemEntity f in Directory(docsRoot).listSync(recursive: true))
        if (f is File)
          ('docs/${p.relative(f.path, from: docsRoot).replaceAll(r'\', '/')}',
              f.readAsBytesSync(), true),
  ];

  final List<String> lines = <String>[];
  final DVAssetEncoding? declared = _declaredEncoding(compression);
  final DVAssetEncoding? encoding = _usableEncoding(declared, codecLibrary);
  if (encoding != declared) {
    lines.add('The native server library has no ${declared!.token} encoder; '
        'the web files are kept in gzip. Rebuild it from dartvel_shelf/rust.');
  }

  // What each distinct file encodes to, by its hash: the same file carried
  // twice is encoded once.
  final Map<String, Uint8List> byHash = <String, Uint8List>{};
  final Map<String, String> hashes = <String, String>{};
  // Each file's encoding by its content and the level it is encoded at
  // ([dvAssetEncodingLevel]).
  final Map<String, String> keys = <String, String>{};
  for (final (String path, Uint8List bytes, bool _) in files) {
    final String hash = sha256.convert(bytes).toString();
    hashes[path] = hash;
    final String key = keys[path] = _encodingKey(
        hash, encoding == null || !path.startsWith('web/') ? null : dvAssetEncodingLevel(path.substring(4), encoding));
    if (encoding != null && dvAssetWorthEncoding(path) && bytes.length >= 64) {
      byHash[key] = bytes;
    }
  }

  final Map<String, Uint8List?> encoded = <String, Uint8List?>{};
  int reused = 0;
  final Directory cache = encodingCache ??
      Directory(p.join(projectRoot, '.dart_tool', 'dartvel', 'asset_encodings'));
  final List<String> missing = <String>[];
  if (encoding != null) {
    for (final String hash in byHash.keys) {
      final File kept = File(p.join(cache.path, '$hash.${encoding.token}'));
      final File none = File('${kept.path}.none');
      if (kept.existsSync()) {
        encoded[hash] = kept.readAsBytesSync();
        reused++;
      } else if (none.existsSync()) {
        encoded[hash] = null;
        reused++;
      } else {
        missing.add(hash);
      }
    }
  }

  if (missing.isNotEmpty && encoding != null) {
    encoded.addAll(await _encodeIntoCache(
      <String, Uint8List>{for (final String hash in missing) hash: byHash[hash]!},
      encoding,
      codecLibrary,
      cache,
    ));
  }

  final List<DVAssetPackEntry> entries = <DVAssetPackEntry>[
    for (final (String path, Uint8List bytes, bool protected) in files)
      DVAssetPackEntry(
        path,
        bytes,
        stored: encoded[keys[path]],
        encoding: encoded[keys[path]] == null ? DVAssetEncoding.identity : encoding!,
        protected: protected,
      ),
  ];
  final Uint8List pack = dvWriteAssetPack(entries);

  int raw = 0;
  int stored = 0;
  final Map<String, int> distinct = <String, int>{};
  for (final DVAssetPackEntry entry in entries) {
    final Uint8List? kept = entry.stored;
    final int size = kept != null && kept.length < entry.bytes.length ? kept.length : entry.bytes.length;
    raw += entry.bytes.length;
    stored += size;
    distinct[hashes[entry.path]!] = size;
  }
  final int distinctBytes = distinct.values.fold(0, (int a, int b) => a + b);
  String mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);
  lines.add('${entries.length} web files, ${mb(raw)} MB, kept in '
      '${mb(distinctBytes)} MB (${encoding?.token ?? 'uncompressed'}; '
      '${missing.length} encoded now, $reused from an earlier build).');
  return DVServerAssetsResult(
    pack: pack,
    encoded: missing.length,
    reused: reused,
    storedBytes: stored,
    distinctBytes: distinctBytes,
    rawBytes: raw,
    lines: lines,
  );
}

DVAssetEncoding? _declaredEncoding(DVAssetCompression compression) =>
    switch (compression) {
      DVAssetCompression.brotli => DVAssetEncoding.br,
      DVAssetCompression.zstd => DVAssetEncoding.zstd,
      DVAssetCompression.gzip => DVAssetEncoding.gzip,
      DVAssetCompression.none => null,
    };

/// [declared], or gzip when it needs the native codec and [library] has none.
DVAssetEncoding? _usableEncoding(DVAssetEncoding? declared, String? library) =>
    (declared == DVAssetEncoding.br || declared == DVAssetEncoding.zstd) &&
            !_hasCodec(library)
        ? DVAssetEncoding.gzip
        : declared;

/// Encodes [byHash] with [encoding] on several isolates and keeps each result
/// in [cache] under its hash (a `.none` marker for one that did not come out
/// smaller). Each file is written beside its name and renamed into place, so
/// a build reading the cache never reads half an encoding.
Future<Map<String, Uint8List?>> _encodeIntoCache(
  Map<String, Uint8List> byHash,
  DVAssetEncoding encoding,
  String? library,
  Directory cache, {
  int? workers,
}) async {
  final List<String> missing = byHash.keys.toList()
    // Largest first, so one big file does not end up alone on the last
    // isolate after the others have finished.
    ..sort((String a, String b) => byHash[b]!.length - byHash[a]!.length);
  final int isolates = max(1, min(missing.length, workers ?? min(8, Platform.numberOfProcessors * 3 ~/ 4)));
  final List<List<String>> shares = <List<String>>[for (int i = 0; i < isolates; i++) <String>[]];
  final List<int> load = List<int>.filled(isolates, 0);
  for (final String hash in missing) {
    int least = 0;
    for (int i = 1; i < isolates; i++) {
      if (load[i] < load[least]) least = i;
    }
    shares[least].add(hash);
    load[least] += byHash[hash]!.length;
  }
  final List<Map<String, Uint8List?>> results = await Future.wait(<Future<Map<String, Uint8List?>>>[
    for (final List<String> share in shares)
      Isolate.run(() => _encodeAll(<String, Uint8List>{for (final String h in share) h: byHash[h]!},
          encoding, library)),
  ]);
  cache.createSync(recursive: true);
  final Map<String, Uint8List?> encoded = <String, Uint8List?>{};
  int written = 0;
  for (final Map<String, Uint8List?> result in results) {
    for (final MapEntry<String, Uint8List?> e in result.entries) {
      encoded[e.key] = e.value;
      final File kept = File(p.join(cache.path, '${e.key}.${encoding.token}'));
      final File target = e.value == null ? File('${kept.path}.none') : kept;
      final File partial = File('${target.path}.partial-$pid-${written++}')
        ..writeAsBytesSync(e.value ?? const <int>[]);
      partial.renameSync(target.path);
    }
  }
  return encoded;
}

/// The encoding cache every project on this machine shares, under the home
/// directory, or null when there is no home directory to put it in.
///
/// An encoding is kept by the hash of the bytes it encodes, so a cache shared
/// between projects is never wrong for any of them; Flutter's engine files,
/// most of a web-server build, are the same bytes in all of them.
Directory? dvSharedAssetEncodings({Map<String, String>? environment}) {
  final Map<String, String> env = environment ?? Platform.environment;
  final String? home = env['HOME'] ?? env['USERPROFILE'];
  if (home == null || home.isEmpty) return null;
  return Directory(p.join(home, '.dartvel', 'cache', 'asset_encodings'));
}

/// Encodes every file under [source] that the pack would encode and [cache]
/// does not have yet, and returns how many it encoded.
///
/// A web-server build runs this on Flutter's own copy of its engine files
/// while Flutter compiles, so the pack finds them encoded.
Future<int> dvPreEncodeAssets({
  required Directory source,
  required Directory cache,
  DVAssetCompression compression = DVAssetCompression.brotli,
  String? codecLibrary,
}) async {
  final DVAssetEncoding? encoding =
      _usableEncoding(_declaredEncoding(compression), codecLibrary);
  if (encoding == null || !source.existsSync()) return 0;
  final Map<String, Uint8List> byHash = <String, Uint8List>{};
  for (final FileSystemEntity entity in source.listSync(recursive: true)) {
    if (entity is! File) continue;
    final String path = p.relative(entity.path, from: source.path).replaceAll(r'\', '/');
    if (!dvAssetWorthEncoding(path)) continue;
    final Uint8List bytes = entity.readAsBytesSync();
    if (bytes.length < 64) continue;
    final String hash = sha256.convert(bytes).toString();
    final File kept = File(p.join(cache.path, '$hash.${encoding.token}'));
    if (kept.existsSync() || File('${kept.path}.none').existsSync()) continue;
    byHash[hash] = bytes;
  }
  if (byHash.isEmpty) return 0;
  await _encodeIntoCache(byHash, encoding, codecLibrary, cache);
  return byHash.length;
}

/// Encodes every file of the web output at [webRoot] that the pack will
/// encode ([dvServerWebFiles], worth encoding) and [cache] does not have yet,
/// on [workers] isolates (by default as many as the pack uses), and returns
/// how many it encoded.
///
/// A web-server build runs this on Flutter's output as soon as it is final,
/// while the semantics read runs, and again once the routes manifest is
/// written: the pack then finds those files encoded instead of encoding them
/// after everything else has finished. A file rewritten after it was encoded
/// here has other bytes, so the pack encodes it again; nothing is stale.
Future<int> dvPreEncodeWebOutput({
  required String webRoot,
  required Directory cache,
  DVAssetCompression compression = DVAssetCompression.brotli,
  String? codecLibrary,
  int? workers,
}) async {
  final DVAssetEncoding? encoding =
      _usableEncoding(_declaredEncoding(compression), codecLibrary);
  if (encoding == null || !Directory(webRoot).existsSync()) return 0;
  final Map<String, Uint8List> byHash = <String, Uint8List>{};
  for (final MapEntry<String, List<int>> file in dvServerWebFiles(webRoot).entries) {
    if (!dvAssetWorthEncoding(file.key) || file.value.length < 64) continue;
    final Uint8List bytes = _bytes(file.value);
    final String key = _encodingKey(sha256.convert(bytes).toString(), dvAssetEncodingLevel(file.key, encoding));
    final File kept = File(p.join(cache.path, '$key.${encoding.token}'));
    if (kept.existsSync() || File('${kept.path}.none').existsSync()) continue;
    byHash[key] = bytes;
  }
  if (byHash.isEmpty) return 0;
  await _encodeIntoCache(byHash, encoding, codecLibrary, cache, workers: workers);
  return byHash.length;
}

/// The routes manifest: every route's SSR-first document, which the binary
/// reads itself (no page fetches it).
const String dvRoutesManifestFile = 'dartvel_routes.json';

/// The brotli level [webPath] (a path in the web output) is encoded at, or
/// null for the codec's highest.
///
/// The routes manifest is encoded at 9. It is the largest file of a
/// web-server build (16.5 MB on dartvel.dev), it is rewritten on every build
/// that changes a page, and it is written after the semantics read, so its
/// encoding is the last thing the pack waits for: 76.5 s at brotli 11 against
/// 4.5 s at 9, for 1.51 MB instead of 1.15 MB inside the binary. Every file a
/// browser downloads stays at the highest level.
int? dvAssetEncodingLevel(String webPath, DVAssetEncoding encoding) =>
    encoding == DVAssetEncoding.br && webPath == dvRoutesManifestFile ? 9 : null;

/// The name an encoding is kept under in the cache: the content's hash, and
/// the level when it is not the highest, so an encoding made at one level is
/// never handed back for another.
String _encodingKey(String hash, int? level) => level == null ? hash : '$hash-q$level';

int? _levelOf(String key) {
  final RegExpMatch? match = RegExp(r'-q(\d+)$').firstMatch(key);
  return match == null ? null : int.parse(match.group(1)!);
}

Uint8List _bytes(List<int> bytes) => bytes is Uint8List ? bytes : Uint8List.fromList(bytes);

bool _hasCodec(String? library) {
  if (library == null || !File(library).existsSync()) return false;
  try {
    return DVNativeCodec.of(DynamicLibrary.open(library)) != null;
  } on Object {
    return false;
  }
}

/// Each of [files], by hash, encoded with [encoding]; null for one that did
/// not come out smaller. Runs on an isolate of its own.
Map<String, Uint8List?> _encodeAll(
    Map<String, Uint8List> files, DVAssetEncoding encoding, String? library) {
  final DVNativeCodec? codec = encoding == DVAssetEncoding.gzip || library == null
      ? null
      : DVNativeCodec.of(DynamicLibrary.open(library));
  return <String, Uint8List?>{
    for (final MapEntry<String, Uint8List> f in files.entries)
      f.key: switch (encoding) {
        DVAssetEncoding.gzip => (() {
            final Uint8List out = Uint8List.fromList(GZipCodec(level: 9).encode(f.value));
            return out.length < f.value.length ? out : null;
          })(),
        _ => codec!.encode(encoding, f.value, level: _levelOf(f.key)),
      },
  };
}

/// Where builds on this machine keep [stage]'s results for each other:
/// `~/.dartvel/cache/<stage>/<version>`. Keyed by content inside, so any
/// project may reuse what another made; one folder per Dartvel [version],
/// because another version's code may make other bytes from the same input.
/// Null without a home directory.
Directory? dvSharedBuildCache(String stage, {required String version, Map<String, String>? environment}) {
  final Map<String, String> env = environment ?? Platform.environment;
  final String? home = env['HOME'] ?? env['USERPROFILE'];
  if (home == null || home.isEmpty) return null;
  return Directory(p.join(home, '.dartvel', 'cache', stage, version));
}

/// Keeps [cache] (one version's folder from [dvSharedBuildCache]) under
/// [maxBytes], removing the files written or used longest ago first, and
/// removes every other version's folder beside it, which no build of this
/// version asks for again.
void dvTrimSharedBuildCache(Directory cache, {int maxBytes = 256 * 1024 * 1024}) {
  final Directory stage = cache.parent;
  if (stage.existsSync()) {
    for (final FileSystemEntity other in stage.listSync()) {
      if (other is Directory && !p.equals(other.path, cache.path)) other.deleteSync(recursive: true);
    }
  }
  if (!cache.existsSync()) return;
  final List<(File, int, DateTime)> files = <(File, int, DateTime)>[
    for (final FileSystemEntity entity in cache.listSync(recursive: true))
      if (entity is File) (entity, entity.lengthSync(), entity.lastModifiedSync()),
  ]..sort(((File, int, DateTime) a, (File, int, DateTime) b) => b.$3.compareTo(a.$3));
  int total = 0;
  for (final (File file, int size, DateTime _) in files) {
    total += size;
    if (total > maxBytes) file.deleteSync();
  }
}

/// The isolates a web-server build encodes its web output on ahead of the
/// pack ([dvPreEncodeWebOutput]). Few: it runs beside the semantics read,
/// whose browser tabs are sized to the cores, and a cold build's long pole
/// is the read, not this.
const int dvPreEncodeWorkers = 2;
