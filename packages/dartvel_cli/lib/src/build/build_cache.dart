/// The build cache: a step whose every input is unchanged reuses what it
/// produced last time instead of running again.
///
/// Two steps of `dartvel build web` and `web-server` are slow enough to be
/// worth it: Flutter's own web build, and reading each route's semantics tree
/// in a browser, which for a site of sixty routes is ten minutes or more on a
/// loaded machine.
///
/// The rule this keeps is that a cached result is never stale. A key is a
/// SHA-256 over the *contents* of every input that can change the output, so
/// one changed byte anywhere is a different key and a fresh build. Hashing
/// file names would reuse a build after an edit; hashing modification times
/// would rebuild after a checkout that changed nothing.
///
/// An entry is a directory under `.dartvel/cache/<stage>/<key>/` holding the
/// files and a `manifest.json` written last, listing each file with its size
/// and hash. An entry without a manifest, or whose files do not match it, is
/// a build that was interrupted or a disk that was tampered with: it is
/// deleted and the step runs. Entries beyond [DVBuildCache.keepPerStage] are
/// pruned oldest first, and so is anything over [DVBuildCache.maxBytes].
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'source_closure.dart';

/// Bumped when the semantics capture changes what it writes, so captures
/// from an older capture are never reused.
const int dvSemanticsCaptureVersion = 8; // 2: walks into landmark wrappers (header, nav, main). 3: first-frame pictures are lossless. 4: no first-frame pictures. 5: SSR-first layout read at its own width and scheme. 6: each entry keeps the code files its tab fetched (capture_deps.dart). 7: how the page was drawn (unanswered backend calls, empty headings) beside each tree. 8: the paint snapshot reports the region the page scrolls in (pg) and pins what the layout keeps outside it.

/// Where the cache lives inside a project, when it is not shared.
const String dvBuildCacheDirectory = '.dartvel/cache';

/// The cache every checkout of the app at [projectRoot] shares:
/// `~/.dartvel/cache/builds/<package name>` (beside the stages every project shares), or
/// `<DARTVEL_BUILD_CACHE>/<package name>`.
///
/// A release builds each app from a fresh worktree, so a cache inside the
/// checkout was always empty: the web compile and every page capture again,
/// for code another checkout of the same app had built an hour before (owner,
/// 1 Dec 2026). Entries are keyed by what went into them, so sharing them
/// between checkouts of one app is safe; the package name keeps apps apart.
String dvSharedBuildCacheRoot(String projectRoot, {Map<String, String>? environment}) {
  final Map<String, String> env = environment ?? Platform.environment;
  String name = p.basename(p.normalize(p.absolute(projectRoot)));
  final File pubspec = File(p.join(projectRoot, 'pubspec.yaml'));
  if (pubspec.existsSync()) {
    try {
      final Object? doc = loadYaml(pubspec.readAsStringSync());
      final Object? declared = doc is Map ? doc['name'] : null;
      if (declared is String && declared.trim().isNotEmpty) name = declared.trim();
    } on Object {
      // An unreadable pubspec keeps the folder's name.
    }
  }
  final String? chosen = env['DARTVEL_BUILD_CACHE'];
  final String base = chosen != null && chosen.trim().isNotEmpty
      ? chosen.trim()
      : p.join(env['HOME'] ?? env['USERPROFILE'] ?? p.join(projectRoot, '..'), '.dartvel', 'cache', 'builds');
  return p.join(base, name);
}

/// A content hash that can be fed paths, files, directories and text in a
/// fixed order, so the same inputs always give the same key.
class DVContentHash {
  final List<int> _parts = <int>[];

  /// Each input by its label, with a hash of its value or contents: what
  /// the build compares with the last build's to say what changed
  /// (build_changes.dart). The key is [digest], not this.
  final Map<String, String> inputs = <String, String>{};

  void addText(String label, String value) {
    final List<int> bytes = utf8.encode(value);
    inputs[label] = sha256.convert(bytes).toString();
    _parts
      ..addAll(utf8.encode('$label\u0000'))
      ..addAll(bytes)
      ..add(0);
  }

  /// A file's contents under its project-relative name. A missing file is
  /// recorded as missing: deleting an input changes the key too.
  void addFile(String label, File file) {
    _parts.addAll(utf8.encode('file\u0000$label\u0000'));
    if (file.existsSync()) {
      final Digest digest = sha256.convert(file.readAsBytesSync());
      inputs[label] = digest.toString();
      _parts.addAll(digest.bytes);
    } else {
      inputs[label] = '<missing>';
      _parts.addAll(utf8.encode('<missing>'));
    }
    _parts.add(0);
  }

  /// Every file under [directory], in sorted order, named relative to
  /// [relativeTo]. A missing directory is recorded as missing.
  void addDirectory(
    String label,
    Directory directory, {
    required String relativeTo,
    bool Function(String relative)? skip,
  }) {
    if (!directory.existsSync()) {
      addText('dir:$label', '<missing>');
      return;
    }
    final List<File> files = <File>[
      for (final FileSystemEntity entity in directory.listSync(
        recursive: true,
        followLinks: false,
      ))
        if (entity is File) entity,
    ]..sort((File a, File b) => a.path.compareTo(b.path));
    for (final File file in files) {
      final String relative = p
          .relative(file.path, from: relativeTo)
          .replaceAll(r'\', '/');
      if (skip != null && skip(relative)) continue;
      addFile(relative, file);
    }
  }

  String get digest => sha256.convert(_parts).toString();
}

/// The key of a Flutter web build in [projectRoot]: its sources, assets and
/// configuration, every package it depends on by path, the Flutter and
/// Dartvel versions, and the arguments the build is run with.
String dvWebBuildKey({
  required String projectRoot,
  required List<String> flutterArguments,
  required String platform,
  required String profile,
  required String dartvelVersion,
  required String flutterVersion,
}) =>
    dvWebBuildInputs(
      projectRoot: projectRoot,
      flutterArguments: flutterArguments,
      platform: platform,
      profile: profile,
      dartvelVersion: dartvelVersion,
      flutterVersion: flutterVersion,
    ).digest;

/// The inputs [dvWebBuildKey] is the digest of, each by name.
DVContentHash dvWebBuildInputs({
  required String projectRoot,
  required List<String> flutterArguments,
  required String platform,
  required String profile,
  required String dartvelVersion,
  required String flutterVersion,
}) {
  final DVContentHash hash = DVContentHash()
    ..addText('stage', 'flutter-web')
    ..addText('platform', platform)
    ..addText('profile', profile)
    ..addText('dartvel', dartvelVersion)
    ..addText('flutter', flutterVersion)
    ..addText('arguments', flutterArguments.join('\u0001'));
  for (final String name in <String>[
    'pubspec.yaml',
    'pubspec.lock',
    'analysis_options.yaml',
    'build.yaml',
    'dartvel.yaml',
    'l10n.yaml',
  ]) {
    hash.addFile(name, File(p.join(projectRoot, name)));
  }
  // The Dart the compile reads: what its entry reaches (lib/ holds the
  // generated client too, so generation is covered by it).
  final String entry = _flutterTarget(flutterArguments) ?? 'lib/main.dart';
  dvAddCompiledSources(hash, projectRoot, <String>[p.join(projectRoot, entry)]);
  for (final String definesFile in _definesFiles(flutterArguments)) {
    hash.addFile(
      'defines:$definesFile',
      File(p.isAbsolute(definesFile) ? definesFile : p.join(projectRoot, definesFile)),
    );
  }
  hash.addDirectory(
    'web',
    Directory(p.join(projectRoot, 'web')),
    relativeTo: projectRoot,
  );
  for (final String asset in dvDeclaredAssetPaths(projectRoot)) {
    final String path = p.join(projectRoot, asset);
    if (FileSystemEntity.isDirectorySync(path)) {
      hash.addDirectory(
        'asset:$asset',
        Directory(path),
        relativeTo: projectRoot,
      );
    } else {
      hash.addFile('asset:$asset', File(path));
    }
  }
  // A package depended on by path is source, not a version: its lock entry
  // does not change when its code does. Hosted packages are pinned by the
  // lockfile above.
  for (final ({String name, String root}) package in dvPathDependencies(
    projectRoot,
  )) {
    hash.addFile(
      'package:${package.name}/pubspec.yaml',
      File(p.join(package.root, 'pubspec.yaml')),
    );
    for (final asset in dvDeclaredAssetPaths(package.root)) {
      final path = p.join(package.root, asset);
      if (FileSystemEntity.isDirectorySync(path)) {
        hash.addDirectory('package:${package.name}/asset:$asset', Directory(path), relativeTo: package.root);
      } else {
        hash.addFile('package:${package.name}/asset:$asset', File(path));
      }
    }
  }
  return hash;
}

/// Adds to [hash] the Dart a compile from [entries] reads, and the files of
/// `lib/` that are not Dart, in the project at [projectRoot] and every
/// package it depends on by path.
///
/// The Dart is the import closure of [entries] (source_closure.dart): a file
/// no entry reaches cannot change what the compiler writes, so editing one
/// keeps the compile. When the closure cannot be known with certainty -- no
/// package configuration, or a directive the scanner cannot read -- every
/// file of each `lib/` counts, as it did before closures. [virtual] is the
/// text of entries not yet on disk.
void dvAddCompiledSources(
  DVContentHash hash,
  String projectRoot,
  List<String> entries, {
  Map<String, String> virtual = const <String, String>{},
}) {
  final List<({String name, String root})> dependencies = dvPathDependencies(projectRoot);
  final List<DVLocalPackage>? packages = dvLocalPackages(projectRoot, dependencies);
  final DVSourceClosure? closure = packages == null
      ? null
      : dvSourceClosure(entries: entries, packages: packages, virtual: virtual);
  final List<({String label, String root})> libs = <({String label, String root})>[
    (label: 'lib', root: projectRoot),
    for (final ({String name, String root}) dependency in dependencies)
      (label: 'package:${dependency.name}', root: dependency.root),
  ];
  String label(String file) {
    for (final ({String label, String root}) lib in libs.skip(1)) {
      if (p.isWithin(lib.root, file)) return '${lib.label}/${p.relative(file, from: lib.root).replaceAll(r'\', '/')}';
    }
    return p.isWithin(projectRoot, file) ? p.relative(file, from: projectRoot).replaceAll(r'\', '/') : file;
  }

  void addEntry(String file) {
    if (virtual.containsKey(file)) {
      hash.addText('virtual:${label(file)}', virtual[file]!);
    } else {
      hash.addFile(label(file), File(file));
    }
  }

  if (closure == null) {
    hash.addText('sources', 'every file');
    for (final ({String label, String root}) lib in libs) {
      hash.addDirectory(lib.label, Directory(p.join(lib.root, 'lib')), relativeTo: lib.root);
    }
    // The entries themselves, which need not be under lib/ (the generated
    // backend is in .dart_tool).
    entries.map((String entry) => p.normalize(p.absolute(entry))).forEach(addEntry);
    return;
  }
  hash
    ..addText('sources', 'closure')
    ..addFile('package_config', File(p.join(projectRoot, '.dart_tool', 'package_config.json')));

  closure.files.forEach(addEntry);
  for (final ({String label, String root}) lib in libs) {
    hash.addDirectory(
      '${lib.label}:not-dart',
      Directory(p.join(lib.root, 'lib')),
      relativeTo: lib.root,
      skip: (String relative) => relative.endsWith('.dart'),
    );
  }
}

/// The entry `--target`/`-t` names in Flutter's [arguments], or null.
String? _flutterTarget(List<String> arguments) {
  for (int i = 0; i < arguments.length; i++) {
    final String argument = arguments[i];
    if ((argument == '--target' || argument == '-t') && i + 1 < arguments.length) return arguments[i + 1];
    if (argument.startsWith('--target=')) return argument.substring('--target='.length);
  }
  return null;
}

/// The files `--dart-define-from-file` names in Flutter's [arguments].
List<String> _definesFiles(List<String> arguments) => <String>[
  for (int i = 0; i < arguments.length; i++)
    if (arguments[i].startsWith('--dart-define-from-file='))
      arguments[i].substring('--dart-define-from-file='.length)
    else if (arguments[i] == '--dart-define-from-file' && i + 1 < arguments.length)
      arguments[i + 1],
];

/// The asset paths `flutter: assets:` declares in [projectRoot]'s pubspec, as
/// including fonts and both the string and map forms of assets.
List<String> dvDeclaredAssetPaths(String projectRoot) {
  final pubspec = File(p.join(projectRoot, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return const [];
  final decoded = loadYaml(pubspec.readAsStringSync());
  final flutter = decoded is Map ? decoded['flutter'] : null;
  if (flutter is! Map) return const [];
  final paths = <String>[];
  final assets = flutter['assets'];
  if (assets is List) {
    for (final asset in assets) {
      final path = asset is Map ? asset['path'] : asset;
      if (path is String) paths.add(path);
    }
  }
  final families = flutter['fonts'];
  if (families is List) {
    for (final family in families) {
      final fonts = family is Map ? family['fonts'] : null;
      if (fonts is! List) continue;
      for (final font in fonts) {
        final path = font is Map ? font['asset'] : null;
        if (path is String) paths.add(path);
      }
    }
  }
  return paths;
}

/// The packages [projectRoot] resolves to a directory on disk outside any
/// package cache or SDK: path dependencies, whose source is part of the build.
List<({String name, String root})> dvPathDependencies(String projectRoot) {
  final File config = File(
    p.join(projectRoot, '.dart_tool', 'package_config.json'),
  );
  if (!config.existsSync()) return const <({String name, String root})>[];
  final Object? decoded;
  try {
    decoded = jsonDecode(config.readAsStringSync());
  } on FormatException {
    return const <({String name, String root})>[];
  }
  final Object? packages = decoded is Map ? decoded['packages'] : null;
  if (packages is! List) return const <({String name, String root})>[];
  final List<({String name, String root})> found =
      <({String name, String root})>[];
  for (final Object? package in packages) {
    if (package is! Map) continue;
    final Object? name = package['name'];
    final Object? rootUri = package['rootUri'];
    if (name is! String || rootUri is! String) continue;
    final Uri uri = Uri.parse(rootUri);
    final String root = uri.isAbsolute
        ? (uri.scheme == 'file' ? uri.toFilePath() : '')
        : p.normalize(p.join(projectRoot, '.dart_tool', uri.toFilePath()));
    if (root.isEmpty) continue;
    final String normalized = root.replaceAll(r'\', '/');
    if (normalized.contains('/.pub-cache/') ||
        normalized.contains('/Pub/Cache/') ||
        normalized.contains('/flutter/packages/') ||
        normalized.contains('/bin/cache/') ||
        p.equals(p.normalize(root), p.normalize(projectRoot))) {
      continue;
    }
    found.add((name: name, root: root));
  }
  return found;
}

/// What a route's semantics capture reads: every file of the web output
/// [web] except those in [skip], keyed by content.
///
/// One value is left out of `flutter_bootstrap.js`: Flutter writes a fresh
/// `serviceWorkerVersion` on every compile, even of unchanged code, and it
/// only names Flutter's own deprecated worker (which Dartvel's replaces). It
/// cannot change what a page shows, and keeping it would make every
/// recompile recapture every route.
String dvCaptureInputHash(Directory web, {Set<String> skip = const <String>{}}) {
  final DVContentHash hash = DVContentHash();
  if (!web.existsSync()) return (hash..addText('web', '<missing>')).digest;
  final List<File> files = <File>[
    for (final FileSystemEntity entity in web.listSync(recursive: true, followLinks: false))
      if (entity is File) entity,
  ]..sort((File a, File b) => a.path.compareTo(b.path));
  for (final File file in files) {
    final String relative = p.relative(file.path, from: web.path).replaceAll(r'\', '/');
    if (skip.contains(relative)) continue;
    if (relative == 'flutter_bootstrap.js') {
      hash.addText(
        'file:$relative',
        file
            .readAsStringSync()
            .replaceAll(RegExp(r'serviceWorkerVersion: "\d+"'), 'serviceWorkerVersion: ""')
            .replaceAll(RegExp(r'flutter_service_worker\.js\?v=\d+'), 'flutter_service_worker.js?v=')
            // Its hashes of the app's code files: each is tracked by the
            // routes whose tab fetched it (capture_deps.dart).
            .replaceAllMapped(
                RegExp(r'"(main\.dart(?:\.js|\.js_\d+\.part\.js|\.wasm|\.mjs|_module\d+\.wasm))":"[0-9a-f]{64}"'),
                (Match match) => '"${match.group(1)}":""'),
      );
    } else {
      hash.addFile(relative, file);
    }
  }
  return hash.digest;
}

/// A hash of every file in [directory], for keying what is derived from it.
String dvDirectoryHash(Directory directory) {
  final DVContentHash hash = DVContentHash()
    ..addDirectory('', directory, relativeTo: directory.path);
  return hash.digest;
}

/// The cache in one project.
class DVBuildCache {
  DVBuildCache(
    this.projectRoot, {
    String? root,
    this.enabled = true,
    this.keepPerStage = 3,
    this.maxBytes = 2 * 1024 * 1024 * 1024,
  }) : cacheRoot = root ?? p.join(projectRoot, dvBuildCacheDirectory);

  final String projectRoot;

  /// The folder the entries are kept in: [dvSharedBuildCacheRoot] for a
  /// build, or the checkout's own `.dartvel/cache` when none is given.
  final String cacheRoot;

  /// False with `--no-cache`: nothing is read, and nothing is written.
  final bool enabled;

  /// How many entries each stage keeps; older ones are pruned.
  final int keepPerStage;

  /// The most the whole cache may hold; the oldest entries go first.
  final int maxBytes;

  Directory _entry(String stage, String key) =>
      Directory(p.join(cacheRoot, stage, key));

  /// Puts the files of entry [key] of [stage] into [target], replacing what
  /// is there, and returns true; false (and [target] untouched) when there is
  /// no valid entry.
  bool restore(String stage, String key, Directory target) {
    if (!enabled) return false;
    final Directory entry = _entry(stage, key);
    final Map<String, ({int size, String hash})>? manifest = _validManifest(
      entry,
    );
    if (manifest == null) return false;
    if (target.existsSync()) target.deleteSync(recursive: true);
    target.createSync(recursive: true);
    for (final String relative in manifest.keys) {
      final File source = File(p.join(entry.path, 'files', relative));
      final File destination = File(p.join(target.path, relative));
      destination.parent.createSync(recursive: true);
      source.copySync(destination.path);
    }
    // Touched, so pruning keeps what is in use.
    File(p.join(entry.path, 'manifest.json'))
        .setLastModifiedSync(DateTime.now());
    return true;
  }

  /// Copies every file of [source] into entry [key] of [stage]. The manifest
  /// is written last, so an entry interrupted half way has none and is never
  /// read.
  ///
  /// [prune] false leaves pruning to the caller: a stage that holds many
  /// entries from one build (a capture per route) prunes by group instead,
  /// with [pruneGroups].
  void store(String stage, String key, Directory source, {bool prune = true}) {
    if (!enabled || !source.existsSync()) return;
    final Directory entry = _entry(stage, key);
    final Directory staging = Directory('${entry.path}.partial-$pid');
    if (staging.existsSync()) staging.deleteSync(recursive: true);
    staging.createSync(recursive: true);
    final Map<String, Object?> files = <String, Object?>{};
    for (final FileSystemEntity entity in source.listSync(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      final String relative = p
          .relative(entity.path, from: source.path)
          .replaceAll(r'\', '/');
      final File copy = File(p.join(staging.path, 'files', relative));
      copy.parent.createSync(recursive: true);
      entity.copySync(copy.path);
      final List<int> bytes = copy.readAsBytesSync();
      files[relative] = <String, Object?>{
        'size': bytes.length,
        'sha256': sha256.convert(bytes).toString(),
      };
    }
    File(p.join(staging.path, 'manifest.json'))
        .writeAsStringSync(jsonEncode(<String, Object?>{'files': files}));
    if (entry.existsSync()) entry.deleteSync(recursive: true);
    entry.parent.createSync(recursive: true);
    staging.renameSync(entry.path);
    if (prune) this.prune(stage);
  }

  /// Keeps the newest [keep] stages whose names start with [prefix], each
  /// stage being one group of entries (every route's capture of one web
  /// build), then trims the whole cache to [maxBytes].
  void pruneGroups(String prefix, {int keep = 3}) {
    final Directory all = Directory(cacheRoot);
    if (!all.existsSync()) return;
    final List<Directory> groups =
        <Directory>[
          for (final FileSystemEntity entity in all.listSync())
            if (entity is Directory &&
                p.basename(entity.path).startsWith(prefix))
              entity,
        ]..sort(
          (Directory a, Directory b) =>
              b.statSync().modified.compareTo(a.statSync().modified),
        );
    for (final Directory old in groups.skip(keep)) {
      old.deleteSync(recursive: true);
    }
    prune('');
  }

  /// Whether entry [key] of [stage] is there and valid.
  bool has(String stage, String key) =>
      enabled && _validManifest(_entry(stage, key)) != null;

  /// The manifest of [entry] when every file it lists is there with the size
  /// and hash it records; otherwise null, and the entry is deleted.
  Map<String, ({int size, String hash})>? _validManifest(Directory entry) {
    final File manifestFile = File(p.join(entry.path, 'manifest.json'));
    if (!manifestFile.existsSync()) {
      if (entry.existsSync()) entry.deleteSync(recursive: true);
      return null;
    }
    try {
      final Object? decoded = jsonDecode(manifestFile.readAsStringSync());
      final Object? files = decoded is Map ? decoded['files'] : null;
      if (files is! Map) throw const FormatException('no files');
      final Map<String, ({int size, String hash})> manifest =
          <String, ({int size, String hash})>{};
      for (final MapEntry<Object?, Object?> file in files.entries) {
        final Object? details = file.value;
        if (file.key is! String || details is! Map)
          throw const FormatException('bad entry');
        final relative = file.key! as String;
        if (p.isAbsolute(relative) || relative.contains('\\') ||
            relative.split('/').any((part) => part == '..' || part.isEmpty || part == '.')) {
          throw const FormatException('unsafe path');
        }
        final stored = File(p.join(entry.path, 'files', relative));
        if (!stored.existsSync()) throw const FormatException('missing file');
        final List<int> bytes = stored.readAsBytesSync();
        final String hash = sha256.convert(bytes).toString();
        if (bytes.length != details['size'] || hash != details['sha256']) {
          throw const FormatException('changed file');
        }
        manifest[file.key! as String] = (size: bytes.length, hash: hash);
      }
      return manifest;
    } on Object {
      entry.deleteSync(recursive: true);
      return null;
    }
  }

  /// Keeps the newest [keepPerStage] entries of [stage], then trims the whole
  /// cache to [maxBytes], oldest first.
  void prune(String stage) {
    final Directory stageDirectory = Directory(
      p.join(cacheRoot, stage),
    );
    if (stage.isNotEmpty && stageDirectory.existsSync()) {
      final List<Directory> entries = _entriesNewestFirst(stageDirectory);
      for (final Directory old in entries.skip(keepPerStage)) {
        old.deleteSync(recursive: true);
      }
    }
    final Directory all = Directory(cacheRoot);
    if (!all.existsSync()) return;
    final List<Directory> everything = <Directory>[
      for (final FileSystemEntity stageEntity in all.listSync())
        if (stageEntity is Directory) ..._entriesNewestFirst(stageEntity),
    ]..sort((Directory a, Directory b) => _touched(b).compareTo(_touched(a)));
    // The newest entry stays even when it alone is over the cap: it is the
    // one the next build will ask for.
    int total = 0;
    for (final (int index, Directory entry) in everything.indexed) {
      total += _size(entry);
      if (index > 0 && total > maxBytes) entry.deleteSync(recursive: true);
    }
  }

  static List<Directory> _entriesNewestFirst(Directory stage) => <Directory>[
    for (final FileSystemEntity entity in stage.listSync())
      if (entity is Directory && !entity.path.contains('.partial-')) entity,
  ]..sort((Directory a, Directory b) => _touched(b).compareTo(_touched(a)));

  static DateTime _touched(Directory entry) {
    final File manifest = File(p.join(entry.path, 'manifest.json'));
    return manifest.existsSync()
        ? manifest.lastModifiedSync()
        : DateTime.fromMillisecondsSinceEpoch(0);
  }

  static int _size(Directory entry) {
    int total = 0;
    for (final FileSystemEntity entity in entry.listSync(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is File) total += entity.lengthSync();
    }
    return total;
  }
}
