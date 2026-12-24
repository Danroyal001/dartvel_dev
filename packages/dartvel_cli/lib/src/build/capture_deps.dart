/// What a route's semantics capture depends on, so it is read again only
/// when something it could have read has changed.
///
/// A capture used to be keyed by the whole web output. An edit to one line of
/// one page (sigmadev.digital's about page) changed `main.dart.js`, six of its
/// parts and one wasm module of 370, and not `main.dart.wasm`, yet all 225
/// routes were read again, eleven minutes of a 23-minute build.
///
/// A route now depends on two things:
///
/// * every file of the web output except the app's code files
///   ([dvCaptureStaticHash]): the shell, the bootstrap, the engine, fonts,
///   images, manifests. Any of them can change any page, so a change to one
///   reads every route again, as before;
/// * the app's code files the route's browser tab actually fetched, from the
///   tab's boot to the end of the route's read ([dvAppCodeHashes]), including
///   what the routes read before it in the same tab ran, since their code
///   left its state in the app.
///
/// A route whose code files are all byte-identical runs the same code on the
/// same files and draws the same tree; one whose code changed, or which never
/// fetched any code at all, is read again. When in doubt it is read.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'build_cache.dart' show dvCaptureInputHash;
import 'pwa_service_worker.dart' show dvServiceWorkerAssetsFile;
import 'seo_cards.dart' show dvSeoCardFolder;

/// The app's own compiled code at the top of the web output: dart2js's
/// `main.dart.js` and its deferred parts, and dart2wasm's `main.dart.wasm`,
/// `main.dart.mjs` and deferred modules. Each is fetched by the page itself
/// (never by a worker), so the read sees every one a route loads.
final RegExp _appCode = RegExp(r'^main\.dart(\.js|\.js_\d+\.part\.js|\.wasm|\.mjs|_module\d+\.wasm)$');

/// Whether [relative] (a path in the web output) is one of the app's code
/// files.
bool dvIsAppCodeFile(String relative) => _appCode.hasMatch(relative);

/// The web-output path of [url] when it is one of the app's code files
/// fetched from [base] (the capture's own server); null otherwise.
String? dvAppCodePathOf(String url, String base) {
  final Uri? uri = Uri.tryParse(url);
  final Uri? origin = Uri.tryParse(base);
  if (uri == null || origin == null) return null;
  if (uri.scheme != origin.scheme || uri.host != origin.host || uri.port != origin.port) return null;
  final String path = uri.path.startsWith('/') ? uri.path.substring(1) : uri.path;
  return dvIsAppCodeFile(path) ? path : null;
}

/// What the build writes into the web output after the read, from it, and no
/// page loads: the routes manifest, the service worker's file list and the
/// link-preview cards. A build finds the last build's still there, so they
/// would key the read on what it produced last time.
const Set<String> dvWrittenAfterTheRead = <String>{'dartvel_routes.json', dvServiceWorkerAssetsFile};

/// The content hash of every file of [web] but the app's code files, what
/// the build writes after the read ([dvWrittenAfterTheRead], the cards under
/// [dvSeoCardFolder]) and [skip], with Flutter's per-compile service worker
/// version and its bootstrap's hashes of the app's code files left out as
/// [dvCaptureInputHash] leaves them out: each code file keys only the routes
/// that fetched it.
String dvCaptureStaticHash(Directory web, {Set<String> skip = const <String>{}}) {
  final Set<String> left = <String>{...skip, ...dvWrittenAfterTheRead};
  if (web.existsSync()) {
    for (final FileSystemEntity entity in web.listSync(followLinks: false)) {
      if (entity is File && dvIsAppCodeFile(p.basename(entity.path))) left.add(p.basename(entity.path));
    }
    final Directory cards = Directory(p.join(web.path, dvSeoCardFolder));
    if (cards.existsSync()) {
      for (final FileSystemEntity entity in cards.listSync(recursive: true, followLinks: false)) {
        if (entity is File) left.add(p.relative(entity.path, from: web.path).replaceAll(r'\', '/'));
      }
    }
  }
  return dvCaptureInputHash(web, skip: left);
}

/// Each of [paths] in [web] with the SHA-256 of its content, or `<missing>`.
Map<String, String> dvAppCodeHashes(Directory web, Iterable<String> paths) {
  final List<String> sorted = paths.toSet().toList()..sort();
  return <String, String>{
    for (final String path in sorted) path: _hashOf(web, path),
  };
}

/// Whether every code file in [recorded] (from [dvAppCodeHashes] when the
/// route was read) is still what it was in [web]. A record naming no code
/// file, or a path that is not a code file, never holds.
///
/// With [hashes] (one per build, for [web]), each code file is read and
/// hashed once for every route the build checks instead of once per route
/// that fetched it.
bool dvCaptureDepsHold(Map<String, String> recorded, Directory web, {DVAppCodeHashes? hashes}) {
  if (recorded.isEmpty) return false;
  for (final MapEntry<String, String> file in recorded.entries) {
    if (!dvIsAppCodeFile(file.key)) return false;
    final String now = hashes != null && hashes.web.path == web.path ? hashes.of(file.key) : _hashOf(web, file.key);
    if (now != file.value) return false;
  }
  return true;
}

/// The content hash of each of the app's code files in [web], read once.
///
/// One build checks every route's capture against one web output, and the
/// routes share their code: a warm rebuild of dartvel.dev hashed 3780 files,
/// 328 MB, to look at 8.7 MB of code. Only for as long as [web] does not
/// change, so a build makes one after its web output is final and drops it.
class DVAppCodeHashes {
  DVAppCodeHashes(this.web);

  final Directory web;
  final Map<String, String> _hashes = <String, String>{};

  /// How many files have been read and hashed.
  int get filesRead => _hashes.length;

  /// [path]'s hash, as [dvAppCodeHashes] records it.
  String of(String path) => _hashes.putIfAbsent(path, () => _hashOf(web, path));
}

/// [recorded] as the file a cache entry keeps it in, and back.
String dvEncodeCaptureDeps(Map<String, String> recorded) => jsonEncode(recorded);

Map<String, String>? dvDecodeCaptureDeps(String source) {
  try {
    final Object? decoded = jsonDecode(source);
    if (decoded is! Map) return null;
    return <String, String>{
      for (final MapEntry<Object?, Object?> entry in decoded.entries)
        if (entry.key is String && entry.value is String) entry.key! as String: entry.value! as String,
    };
  } on FormatException {
    return null;
  }
}

String _hashOf(Directory web, String path) {
  final File file = File(p.join(web.path, path));
  return file.existsSync() ? sha256.convert(file.readAsBytesSync()).toString() : '<missing>';
}
