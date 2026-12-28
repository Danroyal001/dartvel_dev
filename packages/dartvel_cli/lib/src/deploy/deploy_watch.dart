/// `dartvel deploy --watch`: build and deploy again after every edit.
///
/// The watcher only decides *that* something was edited. What to rebuild is
/// the build's own business: every slow step is keyed on what it reads
/// (build_changes.dart), so a backend edit keeps the web compile, an asset
/// edit keeps both compiles, and a deploy of a binary identical to the live
/// one installs nothing.
library;

import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:watcher/watcher.dart';

/// Which paths of a project are not edits: the build's output and caches,
/// generated code, the native folders a build regenerates, and, in a git
/// checkout, whatever the project's own ignore rules leave out.
final class DVDeployWatchFilter {
  DVDeployWatchFilter(this.root, {bool useGit = true}) : _useGit = useGit && _inGitCheckout(root);

  final String root;
  final bool _useGit;
  final Map<String, bool> _gitAnswers = <String, bool>{};

  /// Top-level directories a build writes, never sources.
  static const Set<String> written = <String>{
    'build',
    '.dart_tool',
    '.dartvel',
    '.git',
    '.idea',
    '.vscode',
    // The native folders `dartvel build` generates.
    'android',
    'ios',
    'linux',
    'macos',
    'windows',
    'elinux',
    'tizen',
    'webos',
    'tvos',
  };

  /// Whether a change at [relative] (to the project, `/`-separated) is not
  /// an edit.
  bool ignores(String relative) {
    final List<String> parts = p.posix.split(relative);
    if (parts.isEmpty || written.contains(parts.first)) return true;
    // The generated client and generated parts: written by generation,
    // which every build runs.
    if (parts.length > 1 && parts[0] == 'lib' && parts[1] == 'dartvel_client') return true;
    if (relative.endsWith('.g.dart')) return true;
    // The static-path resolver's entry (static_paths_runner.dart), which a
    // build writes and deletes.
    if (parts.length > 1 && parts[0] == 'test' && parts[1] == 'dartvel_generated') return true;
    if (parts.last.startsWith('.#') || parts.last.endsWith('~') || parts.last.endsWith('.swp')) return true;
    if (!_useGit) return false;
    return _gitAnswers.putIfAbsent(relative, () {
      try {
        return Process.runSync('git', <String>['check-ignore', '-q', '--', relative], workingDirectory: root).exitCode == 0;
      } on ProcessException {
        return false;
      }
    });
  }

  static bool _inGitCheckout(String root) {
    try {
      return Process.runSync('git', <String>['rev-parse', '--show-toplevel'], workingDirectory: root).exitCode == 0;
    } on ProcessException {
      return false;
    }
  }
}

/// Runs [cycle] once per burst of edits, never two at once: edits made
/// while a cycle runs are collected and handed to one cycle right after it.
final class DVDeployWatch {
  DVDeployWatch({
    required this.root,
    required this.cycle,
    DVDeployWatchFilter? filter,
    this.debounce = const Duration(milliseconds: 300),
    this.deployFirst = false,
  }) : filter = filter ?? DVDeployWatchFilter(root);

  final String root;

  /// Builds and deploys; given the edited paths, relative and sorted.
  final Future<void> Function(List<String> changed) cycle;
  final DVDeployWatchFilter filter;
  final Duration debounce;

  /// Runs [cycle] with no paths once the watcher listens: the first deploy,
  /// started only after the sources are read, so an edit saved while it runs
  /// is the next cycle's and never lost.
  final bool deployFirst;

  final Completer<void> _ready = Completer<void>();

  /// Completes once the watcher is listening.
  Future<void> get ready => _ready.future;

  /// Watches until [until] completes.
  Future<void> run({required Future<void> until}) async {
    // Every source's content as it is now, so a save that rewrites the same
    // bytes (an editor, a formatter, generation) is not an edit.
    final Map<String, String?> digests = <String, String?>{};
    for (final FileSystemEntity entity in _sources(Directory(root))) {
      digests[_relative(entity.path)] = _digest(entity.path);
    }
    final Set<String> pending = <String>{};
    Timer? timer;
    bool running = false;
    Future<void>? current;

    Future<void> flush({bool first = false}) async {
      if (running || (pending.isEmpty && !first)) return;
      running = true;
      final List<String> changed = first ? <String>[] : (pending.toList()..sort());
      if (!first) pending.clear();
      try {
        await cycle(changed);
      } finally {
        running = false;
      }
      if (pending.isNotEmpty) current = flush();
    }

    final DirectoryWatcher watcher = DirectoryWatcher(root);
    final StreamSubscription<WatchEvent> subscription = watcher.events.listen((WatchEvent event) {
      final String relative = _relative(event.path);
      if (filter.ignores(relative)) return;
      final String? digest = event.type == ChangeType.REMOVE ? null : _digest(event.path);
      if (digests.containsKey(relative) && digests[relative] == digest) return;
      digests[relative] = digest;
      pending.add(relative);
      timer?.cancel();
      timer = Timer(debounce, () {
        if (!running) current = flush();
      });
    });
    await watcher.ready;
    if (!_ready.isCompleted) _ready.complete();
    if (deployFirst) current = flush(first: true);
    await until;
    timer?.cancel();
    await subscription.cancel();
    await current;
  }

  String _relative(String path) => p.posix.joinAll(p.split(p.relative(path, from: root)));

  Iterable<FileSystemEntity> _sources(Directory directory) sync* {
    final List<FileSystemEntity> entries;
    try {
      entries = directory.listSync(followLinks: false);
    } on FileSystemException {
      return;
    }
    for (final FileSystemEntity entity in entries) {
      final String relative = _relative(entity.path);
      if (entity is Directory) {
        if (filter.ignores(relative)) continue;
        yield* _sources(entity);
      } else if (entity is File && !filter.ignores(relative)) {
        yield entity;
      }
    }
  }

  static String? _digest(String path) {
    try {
      return sha1.convert(File(path).readAsBytesSync()).toString();
    } on FileSystemException {
      return null;
    }
  }
}
