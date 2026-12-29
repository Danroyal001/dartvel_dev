/// Backups of an application's database and its files, and putting one back.
///
/// A backup is a folder: `manifest.json`, the database copy, and every file
/// `DV.FileStorage` holds under `files/`. The manifest records the size and
/// SHA-256 of each, so a copy whose bytes changed on disk is found before it
/// is trusted. A backup is written under another name and renamed when it is
/// whole, so one that died half way is never listed.
///
/// Putting one back never overwrites what is live in place. The copy is
/// restored next to it first -- a new SQLite file, a new PostgreSQL or MySQL
/// database, a new files folder -- and checked there, and only then switched
/// in, keeping what was live beside it as `before-restore`. A restore can be
/// staged and switched in when the server next starts, which is how Studio
/// restores a running server: a database file cannot be swapped under a
/// process that has it open.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../database/adapters.dart' show SqliteDVDatabaseAdapter;
import '../database/connection.dart';
import '../database/postgres_tls.dart' show DVSslMode;
import '../scheduling/cron.dart' show DVCronSchedule;
import '../storage/adapters.dart';
import '../storage/local_io.dart' show DVLocalFileStorageAdapter;

/// A backup that cannot be taken, checked or put back, and why.
class DVBackupException implements Exception {
  const DVBackupException(this.message);
  final String message;
  @override
  String toString() => 'DVBackupException: $message';
}

/// When backups are taken and how many are kept.
final class DVBackupSettings {
  const DVBackupSettings({
    this.schedule = defaultSchedule,
    this.keep = defaultKeep,
    this.maxAge,
    this.enabled = true,
  });

  /// Every night at three, server time.
  static const String defaultSchedule = '0 3 * * *';
  static const int defaultKeep = 7;

  /// A cron expression: minute, hour, day of month, month, day of week.
  final String schedule;

  /// How many backups are kept. The newest are kept; never fewer than one.
  final int keep;

  /// Backups older than this are removed, except the newest one.
  final Duration? maxAge;

  /// Whether the schedule runs. A backup taken by hand is taken either way.
  final bool enabled;

  /// `dartvel.backup` from `pubspec.yaml`:
  /// `{schedule: '0 3 * * *', keep: 7, max_age_days: 30, enabled: true}`.
  ///
  /// Throws [FormatException] for a schedule that does not parse or a count
  /// below one: a typo found at build time, not a night with no backup.
  factory DVBackupSettings.fromConfig(Object? config) {
    if (config == null) return const DVBackupSettings();
    if (config is! Map) {
      throw const FormatException('dartvel.backup must be a map.');
    }
    final Object? schedule = config['schedule'];
    final Object? keep = config['keep'];
    final Object? maxAgeDays = config['max_age_days'] ?? config['maxAgeDays'];
    final Object? enabled = config['enabled'];
    final String expression = schedule == null ? defaultSchedule : '$schedule';
    try {
      DVCronSchedule.parse(expression);
    } on FormatException catch (error) {
      throw FormatException(
          'dartvel.backup.schedule "$expression" is not a cron expression: '
          '${error.message}');
    } on ArgumentError catch (error) {
      throw FormatException(
          'dartvel.backup.schedule "$expression" is not a cron expression: '
          '${error.message}');
    }
    final int count = keep == null ? defaultKeep : int.tryParse('$keep') ?? -1;
    if (count < 1) {
      throw FormatException(
          'dartvel.backup.keep must be a whole number of at least 1, not $keep.');
    }
    final int? days = maxAgeDays == null ? null : int.tryParse('$maxAgeDays');
    if (maxAgeDays != null && (days == null || days < 1)) {
      throw FormatException(
          'dartvel.backup.max_age_days must be a whole number of at least 1, '
          'not $maxAgeDays.');
    }
    return DVBackupSettings(
      schedule: expression,
      keep: count,
      maxAge: days == null ? null : Duration(days: days),
      enabled: enabled != false,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'schedule': schedule,
    'keep': keep,
    if (maxAge != null) 'maxAgeDays': maxAge!.inDays,
    'enabled': enabled,
  };
}

/// One file in a backup.
final class DVBackupEntry {
  const DVBackupEntry({
    required this.path,
    required this.size,
    required this.sha256,
  });

  factory DVBackupEntry.fromJson(Map<Object?, Object?> json) => DVBackupEntry(
    path: '${json['path']}',
    size: (json['size'] as num?)?.toInt() ?? 0,
    sha256: '${json['sha256']}',
  );

  /// For a file, its key in `DV.FileStorage`; for the database, the copy's
  /// name inside the backup.
  final String path;
  final int size;
  final String sha256;

  Map<String, Object?> toJson() => <String, Object?>{
    'path': path,
    'size': size,
    'sha256': sha256,
  };
}

/// The database copy in a backup.
final class DVBackupDatabase extends DVBackupEntry {
  const DVBackupDatabase({
    required this.engine,
    required super.path,
    required super.size,
    required super.sha256,
  });

  factory DVBackupDatabase.fromJson(Map<Object?, Object?> json) =>
      DVBackupDatabase(
        engine: DVDatabaseEngine.values.firstWhere(
          (DVDatabaseEngine e) => e.name == json['engine'],
          orElse: () => throw DVBackupException(
              'The backup names a database engine this version does not '
              'know: ${json['engine']}.'),
        ),
        path: '${json['path']}',
        size: (json['size'] as num?)?.toInt() ?? 0,
        sha256: '${json['sha256']}',
      );

  final DVDatabaseEngine engine;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'engine': engine.name,
    ...super.toJson(),
  };
}

/// A backup: when it was taken and everything in it.
final class DVBackupSnapshot {
  const DVBackupSnapshot({
    required this.id,
    required this.createdAt,
    required this.database,
    required this.files,
  });

  factory DVBackupSnapshot.fromJson(Map<Object?, Object?> json) =>
      DVBackupSnapshot(
        id: '${json['id']}',
        createdAt: DateTime.parse('${json['createdAt']}').toUtc(),
        database: json['database'] is Map
            ? DVBackupDatabase.fromJson(json['database']! as Map)
            : null,
        files: <DVBackupEntry>[
          for (final Object? entry in (json['files'] as List?) ?? const <Object?>[])
            if (entry is Map) DVBackupEntry.fromJson(entry),
        ],
      );

  /// When it was taken, as `20261228T030000000Z`: sortable, and a folder name.
  final String id;
  final DateTime createdAt;

  /// Null when the application has no database to copy.
  final DVBackupDatabase? database;
  final List<DVBackupEntry> files;

  /// Bytes in the backup.
  int get size =>
      (database?.size ?? 0) +
      files.fold<int>(0, (int sum, DVBackupEntry e) => sum + e.size);

  Map<String, Object?> toJson() => <String, Object?>{
    'format': 1,
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'database': database?.toJson(),
    'files': <Object?>[for (final DVBackupEntry e in files) e.toJson()],
  };
}

/// What checking a backup found. Empty [problems] is a backup that restores.
final class DVBackupCheck {
  const DVBackupCheck(this.id, this.problems);
  final String id;
  final List<String> problems;
  bool get ok => problems.isEmpty;
}

/// A restore: put back now, or staged for the next start.
final class DVBackupRestore {
  const DVBackupRestore({required this.id, required this.switched});
  final String id;

  /// Whether the copy is live. False when it waits for the next start.
  final bool switched;
}

/// Runs a database tool: `pg_dump`, `pg_restore`, `psql`, `mysqldump`,
/// `mysql`. [Process.run] outside tests.
typedef DVBackupRun = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
});

Future<ProcessResult> _processRun(
  String executable,
  List<String> arguments, {
  Map<String, String>? environment,
}) =>
    Process.run(executable, arguments, environment: environment);

final RegExp _idPattern = RegExp(r'^\d{8}T\d{9}Z$');

/// Backs up, lists, checks and restores one application's data.
class DVBackups {
  DVBackups({
    required this.directory,
    this.database,
    this.files,
    this.settings = const DVBackupSettings(),
    DateTime Function()? clock,
    DVBackupRun? run,
  })  : _clock = clock ?? DateTime.now,
        _run = run ?? _processRun;

  /// Where backups are kept, one folder each.
  final String directory;

  /// The application's database; null backs up files alone.
  final DVDatabaseConnection? database;

  /// `DV.FileStorage`'s store; null backs up the database alone.
  final DVFileStorageAdapter? files;

  final DVBackupSettings settings;
  final DateTime Function() _clock;
  final DVBackupRun _run;

  static const String _manifest = 'manifest.json';
  static const String _verifiedMarker = 'last-verified-restore';
  static const String _pendingFile = 'pending-restore.json';

  String _folder(String id) {
    if (!_idPattern.hasMatch(id)) {
      throw DVBackupException('"$id" does not name a backup.');
    }
    return p.join(directory, id);
  }

  // ---- create ------------------------------------------------------------

  /// Takes a backup of the database and every file, and returns it.
  Future<DVBackupSnapshot> create() async {
    Directory(directory).createSync(recursive: true);
    DateTime at = _clock().toUtc();
    String id = _idFor(at);
    while (Directory(p.join(directory, id)).existsSync()) {
      at = at.add(const Duration(milliseconds: 1));
      id = _idFor(at);
    }
    final Directory stage = Directory(p.join(directory, '.$id.partial'));
    if (stage.existsSync()) stage.deleteSync(recursive: true);
    stage.createSync(recursive: true);
    try {
      final DVBackupDatabase? db = await _dumpDatabase(stage.path);
      final List<DVBackupEntry> entries = await _copyFiles(stage.path);
      final DVBackupSnapshot snapshot = DVBackupSnapshot(
        id: id,
        createdAt: at,
        database: db,
        files: entries,
      );
      File(p.join(stage.path, _manifest)).writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(snapshot.toJson()),
        flush: true,
      );
      stage.renameSync(p.join(directory, id));
      return snapshot;
    } catch (_) {
      if (stage.existsSync()) stage.deleteSync(recursive: true);
      rethrow;
    }
  }

  static String _idFor(DateTime at) {
    String two(int n) => n.toString().padLeft(2, '0');
    final DateTime u = at.toUtc();
    return '${u.year.toString().padLeft(4, '0')}${two(u.month)}${two(u.day)}'
        'T${two(u.hour)}${two(u.minute)}${two(u.second)}'
        '${u.millisecond.toString().padLeft(3, '0')}Z';
  }

  Future<DVBackupDatabase?> _dumpDatabase(String stage) async {
    final DVDatabaseConnection? db = database;
    if (db == null) return null;
    switch (db.engine) {
      case DVDatabaseEngine.sqlite:
        if (!File(db.database).existsSync()) return null;
        const String name = 'database.sqlite';
        final String target = p.join(stage, name);
        // VACUUM INTO reads one consistent snapshot through SQLite itself,
        // write-ahead log included, while the server keeps writing. A copy of
        // the file alone would miss what is still in the log.
        final SqliteDVDatabaseAdapter source =
            SqliteDVDatabaseAdapter.file(db.database, walMode: false);
        try {
          await source.execute("VACUUM INTO '${target.replaceAll("'", "''")}'");
        } finally {
          source.close();
        }
        return _databaseEntry(DVDatabaseEngine.sqlite, stage, name);
      case DVDatabaseEngine.postgres:
        const String name = 'database.pgdump';
        await _tool('pg_dump', <String>[
          ..._pgConnection(db),
          '--format=custom',
          '--no-owner',
          '--file=${p.join(stage, name)}',
          '--dbname=${db.database}',
        ], _pgEnvironment(db));
        return _databaseEntry(DVDatabaseEngine.postgres, stage, name);
      case DVDatabaseEngine.mysql:
        const String name = 'database.sql';
        await _tool('mysqldump', <String>[
          ..._mysqlConnection(db),
          '--single-transaction',
          '--routines',
          '--triggers',
          '--result-file=${p.join(stage, name)}',
          db.database,
        ], _mysqlEnvironment(db));
        return _databaseEntry(DVDatabaseEngine.mysql, stage, name);
    }
  }

  DVBackupDatabase _databaseEntry(
    DVDatabaseEngine engine,
    String stage,
    String name,
  ) {
    final File file = File(p.join(stage, name));
    return DVBackupDatabase(
      engine: engine,
      path: name,
      size: file.lengthSync(),
      sha256: _hashFile(file),
    );
  }

  /// The prefix inside a local files folder that is this backup folder, so
  /// backups kept there are not copied into the next one.
  String? get _excludedPrefix {
    final DVFileStorageAdapter? store = files;
    if (store is! DVLocalFileStorageAdapter) return null;
    final String root = p.normalize(p.absolute(store.root));
    final String backups = p.normalize(p.absolute(directory));
    if (!p.isWithin(root, backups)) return null;
    return '${p.posix.joinAll(p.split(p.relative(backups, from: root)))}/';
  }

  Future<List<DVBackupEntry>> _copyFiles(String stage) async {
    final DVFileStorageAdapter? store = files;
    if (store == null) return const <DVBackupEntry>[];
    final String? excluded = _excludedPrefix;
    final List<DVBackupEntry> entries = <DVBackupEntry>[];
    for (final String key in await store.list()) {
      if (excluded != null && key.startsWith(excluded)) continue;
      final List<int> bytes = await store.get(key);
      final File out = File(_fileInBackup(stage, key));
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(bytes, flush: true);
      entries.add(DVBackupEntry(
        path: key,
        size: bytes.length,
        sha256: sha256.convert(bytes).toString(),
      ));
    }
    return entries;
  }

  /// Where the file [key] is kept inside the backup at [folder]. A key that
  /// climbs out is refused: it is somebody's data, and a backup written by
  /// another version must not be able to write outside its own folder.
  static String _fileInBackup(String folder, String key) {
    final String base = p.normalize(p.join(folder, 'files'));
    final String path = p.normalize(p.join(base, key));
    if (!p.isWithin(base, path)) {
      throw DVBackupException('The file "$key" would be outside the backup.');
    }
    return path;
  }

  // ---- list --------------------------------------------------------------

  /// Every whole backup, newest first.
  Future<List<DVBackupSnapshot>> list() async {
    final Directory dir = Directory(directory);
    if (!dir.existsSync()) return const <DVBackupSnapshot>[];
    final List<DVBackupSnapshot> found = <DVBackupSnapshot>[];
    for (final FileSystemEntity entity in dir.listSync()) {
      if (entity is! Directory) continue;
      final String name = p.basename(entity.path);
      if (!_idPattern.hasMatch(name)) continue;
      final DVBackupSnapshot? snapshot = _read(name);
      if (snapshot != null) found.add(snapshot);
    }
    found.sort((DVBackupSnapshot a, DVBackupSnapshot b) => b.id.compareTo(a.id));
    return found;
  }

  DVBackupSnapshot? _read(String id) {
    final File manifest = File(p.join(_folder(id), _manifest));
    if (!manifest.existsSync()) return null;
    try {
      final Object? json = jsonDecode(manifest.readAsStringSync());
      if (json is! Map) return null;
      final DVBackupSnapshot snapshot = DVBackupSnapshot.fromJson(json);
      return snapshot.id == id ? snapshot : null;
    } on Object {
      return null;
    }
  }

  DVBackupSnapshot _snapshot(String id) {
    final DVBackupSnapshot? snapshot = _read(id);
    if (snapshot == null) {
      throw DVBackupException('There is no backup $id in $directory.');
    }
    return snapshot;
  }

  /// [id], or the newest backup when [id] is `latest`.
  Future<String> resolve(String id) async {
    if (id != 'latest') return id;
    final List<DVBackupSnapshot> all = await list();
    if (all.isEmpty) throw DVBackupException('There are no backups in $directory.');
    return all.first.id;
  }

  // ---- verify ------------------------------------------------------------

  /// Checks every byte of backup [id] against its manifest and restores its
  /// database into a throwaway copy, which is the only proof it restores.
  /// A backup that passes is recorded as the last verified restore.
  Future<DVBackupCheck> verify(String id) async {
    final DVBackupSnapshot snapshot = _snapshot(id);
    final List<String> problems = _hashProblems(snapshot);
    if (problems.isEmpty && snapshot.database != null) {
      problems.addAll(await _testRestore(snapshot));
    }
    if (problems.isEmpty) {
      File(p.join(directory, _verifiedMarker)).writeAsStringSync(
        '${_clock().toUtc().millisecondsSinceEpoch ~/ 1000}\n',
        flush: true,
      );
    }
    return DVBackupCheck(id, problems);
  }

  /// When a backup last restored cleanly, or null when none has.
  DateTime? get lastVerifiedRestore {
    final File marker = File(p.join(directory, _verifiedMarker));
    if (!marker.existsSync()) return null;
    final int? seconds = int.tryParse(marker.readAsStringSync().trim());
    return seconds == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  }

  List<String> _hashProblems(DVBackupSnapshot snapshot) {
    final String folder = _folder(snapshot.id);
    final List<String> problems = <String>[];
    void check(DVBackupEntry entry, String path, String label) {
      final File file = File(path);
      if (!file.existsSync()) {
        problems.add('$label is missing from the backup.');
      } else if (file.lengthSync() != entry.size ||
          _hashFile(file) != entry.sha256) {
        problems.add('$label has changed since the backup was taken.');
      }
    }

    final DVBackupDatabase? db = snapshot.database;
    if (db != null) check(db, p.join(folder, db.path), 'The database copy');
    for (final DVBackupEntry entry in snapshot.files) {
      check(entry, _fileInBackup(folder, entry.path), 'The file ${entry.path}');
    }
    return problems;
  }

  Future<List<String>> _testRestore(DVBackupSnapshot snapshot) async {
    final DVBackupDatabase db = snapshot.database!;
    final String copy = p.join(_folder(snapshot.id), db.path);
    try {
      switch (db.engine) {
        case DVDatabaseEngine.sqlite:
          final Directory temp =
              Directory.systemTemp.createTempSync('dartvel_backup_verify_');
          try {
            final String file = p.join(temp.path, 'verify.db');
            File(copy).copySync(file);
            final String? problem = await _sqliteProblem(file);
            return problem == null ? const <String>[] : <String>[problem];
          } finally {
            temp.deleteSync(recursive: true);
          }
        case DVDatabaseEngine.postgres:
        case DVDatabaseEngine.mysql:
          final DVDatabaseConnection live = _requireDatabase(db.engine);
          final String name = _sideName(live.database, 'verify');
          await _createDatabase(live, name);
          try {
            await _loadInto(live, name, copy);
          } finally {
            await _dropDatabase(live, name);
          }
          return const <String>[];
      }
    } on DVBackupException catch (error) {
      return <String>['The database copy does not restore: ${error.message}'];
    }
  }

  /// Why the SQLite file at [path] is not a sound database, or null.
  static Future<String?> _sqliteProblem(String path) async {
    SqliteDVDatabaseAdapter? db;
    try {
      db = SqliteDVDatabaseAdapter.file(path, walMode: false);
      final List<Map<String, Object?>> rows =
          await db.query('PRAGMA integrity_check');
      final String answer = rows.isEmpty ? '' : '${rows.first.values.first}';
      if (answer != 'ok') {
        return 'The database copy does not restore: SQLite says "$answer".';
      }
      return null;
    } on Object catch (error) {
      return 'The database copy does not restore: '
          '${error.toString().split('\n').first}';
    } finally {
      db?.close();
    }
  }

  // ---- restore -----------------------------------------------------------

  /// Puts backup [id] back.
  ///
  /// The backup is checked first, and a backup that does not match its
  /// manifest is refused. The database is restored next to the live one and
  /// checked there; local files are copied next to the live folder. With
  /// [switchNow] they are then switched in, and what was live is kept beside
  /// them as `before-restore`. Without it the restore is staged and switched
  /// in by [applyPendingRestore], which a server runs before it opens its
  /// database. Files in a store that is not a folder (a bucket) are written
  /// back object by object when the restore is staged, because a bucket has
  /// nothing to switch.
  Future<DVBackupRestore> restore(String id, {bool switchNow = true}) async {
    final DVBackupSnapshot snapshot = _snapshot(id);
    final List<String> problems = _hashProblems(snapshot);
    if (problems.isNotEmpty) {
      throw DVBackupException(
          'Backup $id was not restored, because it does not match what was '
          'taken: ${problems.join(' ')}');
    }
    final String folder = _folder(id);
    final DVBackupDatabase? db = snapshot.database;
    if (db != null) {
      final DVDatabaseConnection live = _requireDatabase(db.engine);
      final String copy = p.join(folder, db.path);
      switch (db.engine) {
        case DVDatabaseEngine.sqlite:
          final String staged = '${live.database}.restoring';
          _deleteFile(staged);
          Directory(p.dirname(staged)).createSync(recursive: true);
          File(copy).copySync(staged);
          final String? problem = await _sqliteProblem(staged);
          if (problem != null) {
            _deleteFile(staged);
            throw DVBackupException(problem);
          }
        case DVDatabaseEngine.postgres:
        case DVDatabaseEngine.mysql:
          final String staged = _sideName(live.database, 'restoring');
          await _dropDatabase(live, staged);
          await _createDatabase(live, staged);
          try {
            await _loadInto(live, staged, copy);
          } catch (_) {
            await _dropDatabase(live, staged);
            rethrow;
          }
      }
    }
    final DVFileStorageAdapter? store = files;
    bool filesDone = false;
    if (store is DVLocalFileStorageAdapter) {
      final Directory staged = Directory('${p.normalize(store.root)}.restoring');
      if (staged.existsSync()) staged.deleteSync(recursive: true);
      staged.createSync(recursive: true);
      for (final DVBackupEntry entry in snapshot.files) {
        final File out = File(p.join(staged.path, entry.path));
        out.parent.createSync(recursive: true);
        File(_fileInBackup(folder, entry.path)).copySync(out.path);
      }
    } else if (store != null) {
      await _writeObjects(store, snapshot);
      filesDone = true;
    } else {
      filesDone = true;
    }
    File(p.join(directory, _pendingFile)).writeAsStringSync(
      jsonEncode(<String, Object?>{
        'id': id,
        'database': db?.engine.name,
        'filesDone': filesDone,
        'stagedAt': _clock().toUtc().toIso8601String(),
      }),
      flush: true,
    );
    if (!switchNow) return DVBackupRestore(id: id, switched: false);
    await applyPendingRestore();
    return DVBackupRestore(id: id, switched: true);
  }

  Future<void> _writeObjects(
    DVFileStorageAdapter store,
    DVBackupSnapshot snapshot,
  ) async {
    final String folder = _folder(snapshot.id);
    final Set<String> keep = <String>{};
    for (final DVBackupEntry entry in snapshot.files) {
      await store.put(entry.path,
          File(_fileInBackup(folder, entry.path)).readAsBytesSync());
      keep.add(entry.path);
    }
    for (final String key in await store.list()) {
      if (!keep.contains(key)) await store.delete(key);
    }
  }

  /// The backup a staged restore will put back, or null when none is staged.
  String? get pendingRestore {
    final File pending = File(p.join(directory, _pendingFile));
    if (!pending.existsSync()) return null;
    try {
      final Object? json = jsonDecode(pending.readAsStringSync());
      return json is Map ? '${json['id']}' : null;
    } on Object {
      return null;
    }
  }

  /// Switches a staged restore in, and returns its backup's id; null when
  /// nothing is staged. Run before the database is opened.
  Future<String?> applyPendingRestore() async {
    final File pending = File(p.join(directory, _pendingFile));
    if (!pending.existsSync()) return null;
    final Map<Object?, Object?> json =
        jsonDecode(pending.readAsStringSync()) as Map<Object?, Object?>;
    final String id = '${json['id']}';
    final String? engine = json['database'] as String?;
    if (engine != null) {
      final DVDatabaseConnection live = _requireDatabase(
          DVDatabaseEngine.values.firstWhere((DVDatabaseEngine e) => e.name == engine));
      switch (live.engine) {
        case DVDatabaseEngine.sqlite:
          final String staged = '${live.database}.restoring';
          if (File(staged).existsSync()) {
            for (final String suffix in const <String>['', '-wal', '-shm']) {
              final File current = File('${live.database}$suffix');
              final String aside = '${live.database}.before-restore$suffix';
              _deleteFile(aside);
              // The old write-ahead log goes aside with its file: left in
              // place, SQLite would replay it onto the restored database.
              if (current.existsSync()) current.renameSync(aside);
            }
            File(staged).renameSync(live.database);
          }
        case DVDatabaseEngine.postgres:
        case DVDatabaseEngine.mysql:
          await _switchDatabase(live);
      }
    }
    final DVFileStorageAdapter? store = files;
    if (json['filesDone'] != true && store is DVLocalFileStorageAdapter) {
      final String root = p.normalize(store.root);
      final Directory staged = Directory('$root.restoring');
      if (staged.existsSync()) {
        final String? excluded = _excludedPrefix;
        final Directory aside = Directory('$root.before-restore');
        if (aside.existsSync()) aside.deleteSync(recursive: true);
        if (Directory(root).existsSync()) {
          Directory(root).renameSync(aside.path);
        }
        staged.renameSync(root);
        // Backups kept inside the files folder move back into it.
        if (excluded != null) {
          final String name = excluded.substring(0, excluded.length - 1);
          final Directory kept = Directory(p.join(aside.path, name));
          if (kept.existsSync()) {
            final Directory target = Directory(p.join(root, name));
            if (target.existsSync()) target.deleteSync(recursive: true);
            target.parent.createSync(recursive: true);
            kept.renameSync(target.path);
          }
        }
      }
    }
    pending.deleteSync();
    return id;
  }

  // ---- retention ---------------------------------------------------------

  /// Removes what [settings] does not keep, and returns their ids. The newest
  /// backup is always kept.
  Future<List<String>> prune() async {
    final List<DVBackupSnapshot> all = await list();
    final DateTime now = _clock().toUtc();
    final List<String> removed = <String>[];
    for (int i = 1; i < all.length; i++) {
      final DVBackupSnapshot snapshot = all[i];
      final bool tooMany = i >= settings.keep;
      final Duration? maxAge = settings.maxAge;
      final bool tooOld =
          maxAge != null && now.difference(snapshot.createdAt) > maxAge;
      if (tooMany || tooOld) {
        Directory(_folder(snapshot.id)).deleteSync(recursive: true);
        removed.add(snapshot.id);
      }
    }
    // Backups that died half way, a day on.
    final Directory dir = Directory(directory);
    if (dir.existsSync()) {
      for (final FileSystemEntity entity in dir.listSync()) {
        final String name = p.basename(entity.path);
        if (entity is Directory &&
            name.endsWith('.partial') &&
            now.difference(entity.statSync().modified.toUtc()) >
                const Duration(days: 1)) {
          entity.deleteSync(recursive: true);
        }
      }
    }
    return removed;
  }

  // ---- database servers --------------------------------------------------

  DVDatabaseConnection _requireDatabase(DVDatabaseEngine engine) {
    final DVDatabaseConnection? db = database;
    if (db == null) {
      throw const DVBackupException(
          'This backup holds a database, and no database is configured to '
          'put it back into.');
    }
    if (db.engine != engine) {
      throw DVBackupException(
          'This backup holds a ${engine.name} database, and the configured '
          'database is ${db.engine.name}.');
    }
    return db;
  }

  /// `<database>_<what>`: the database a copy is restored into beside [name].
  static String _sideName(String name, String what) => '${name}_dv$what';

  static String _sslMode(DVSslMode mode) => switch (mode) {
    DVSslMode.disable => 'disable',
    DVSslMode.prefer => 'prefer',
    DVSslMode.require => 'require',
    DVSslMode.verifyCa => 'verify-ca',
    _ => 'verify-full',
  };

  static List<String> _pgConnection(DVDatabaseConnection db) => <String>[
    '--host=${db.host}',
    '--port=${db.port == 0 ? 5432 : db.port}',
    '--username=${db.user ?? 'postgres'}',
  ];

  /// The password goes in the environment, never in the arguments, which
  /// anybody on the host can read in the process list.
  static Map<String, String> _pgEnvironment(DVDatabaseConnection db) =>
      <String, String>{
        if (db.password != null) 'PGPASSWORD': db.password!,
        'PGSSLMODE': _sslMode(db.sslMode),
        'PGCONNECT_TIMEOUT': '15',
      };

  static List<String> _mysqlConnection(DVDatabaseConnection db) => <String>[
    '--host=${db.host}',
    '--port=${db.port == 0 ? 3306 : db.port}',
    '--user=${db.user ?? 'root'}',
    '--protocol=TCP',
  ];

  static Map<String, String> _mysqlEnvironment(DVDatabaseConnection db) =>
      <String, String>{if (db.password != null) 'MYSQL_PWD': db.password!};

  static String _pgIdentifier(String name) => '"${name.replaceAll('"', '""')}"';
  static String _mysqlIdentifier(String name) =>
      '`${name.replaceAll('`', '``')}`';

  Future<String> _sql(DVDatabaseConnection live, String sql,
      {String? database}) async {
    if (live.engine == DVDatabaseEngine.postgres) {
      return _tool('psql', <String>[
        ..._pgConnection(live),
        '--dbname=${database ?? 'postgres'}',
        '--no-psqlrc',
        '--tuples-only',
        '--no-align',
        '--set=ON_ERROR_STOP=1',
        '--command=$sql',
      ], _pgEnvironment(live));
    }
    return _tool('mysql', <String>[
      ..._mysqlConnection(live),
      '--batch',
      '--skip-column-names',
      if (database != null) '--database=$database',
      '--execute=$sql',
    ], _mysqlEnvironment(live));
  }

  Future<void> _createDatabase(DVDatabaseConnection live, String name) =>
      _sql(live, live.engine == DVDatabaseEngine.postgres
          ? 'CREATE DATABASE ${_pgIdentifier(name)}'
          : 'CREATE DATABASE ${_mysqlIdentifier(name)}');

  Future<void> _dropDatabase(DVDatabaseConnection live, String name) =>
      _sql(live, live.engine == DVDatabaseEngine.postgres
          ? 'DROP DATABASE IF EXISTS ${_pgIdentifier(name)}'
          : 'DROP DATABASE IF EXISTS ${_mysqlIdentifier(name)}');

  Future<void> _loadInto(
      DVDatabaseConnection live, String name, String copy) async {
    if (live.engine == DVDatabaseEngine.postgres) {
      await _tool('pg_restore', <String>[
        ..._pgConnection(live),
        '--dbname=$name',
        '--no-owner',
        '--exit-on-error',
        copy,
      ], _pgEnvironment(live));
    } else {
      await _sql(live, 'source $copy', database: name);
    }
  }

  /// Renames the restored database into place and keeps the live one as
  /// `<name>_dvbefore`. Nothing may be connected to either while it runs,
  /// which is why a server does it before it opens its own connection.
  Future<void> _switchDatabase(DVDatabaseConnection live) async {
    final String name = live.database;
    final String staged = _sideName(name, 'restoring');
    final String before = _sideName(name, 'before');
    if (live.engine == DVDatabaseEngine.postgres) {
      final String exists = await _sql(live,
          "SELECT 1 FROM pg_database WHERE datname = '${staged.replaceAll("'", "''")}'");
      if (exists.trim() != '1') return;
      await _dropDatabase(live, before);
      await _sql(live,
          'ALTER DATABASE ${_pgIdentifier(name)} RENAME TO ${_pgIdentifier(before)}');
      await _sql(live,
          'ALTER DATABASE ${_pgIdentifier(staged)} RENAME TO ${_pgIdentifier(name)}');
      return;
    }
    // MySQL cannot rename a database; it can move every table between two in
    // one statement, which is atomic.
    final String tables = await _sql(live,
        'SELECT table_name FROM information_schema.tables WHERE table_schema = '
        "'${staged.replaceAll("'", "''")}'");
    final List<String> restored = tables
        .split('\n')
        .map((String t) => t.trim())
        .where((String t) => t.isNotEmpty)
        .toList();
    final String current = await _sql(live,
        'SELECT table_name FROM information_schema.tables WHERE table_schema = '
        "'${name.replaceAll("'", "''")}'");
    final List<String> existing = current
        .split('\n')
        .map((String t) => t.trim())
        .where((String t) => t.isNotEmpty)
        .toList();
    await _dropDatabase(live, before);
    await _createDatabase(live, before);
    final List<String> moves = <String>[
      for (final String t in existing)
        '${_mysqlIdentifier(name)}.${_mysqlIdentifier(t)} TO '
            '${_mysqlIdentifier(before)}.${_mysqlIdentifier(t)}',
      for (final String t in restored)
        '${_mysqlIdentifier(staged)}.${_mysqlIdentifier(t)} TO '
            '${_mysqlIdentifier(name)}.${_mysqlIdentifier(t)}',
    ];
    if (moves.isNotEmpty) await _sql(live, 'RENAME TABLE ${moves.join(', ')}');
    await _dropDatabase(live, staged);
  }

  Future<String> _tool(
    String executable,
    List<String> arguments,
    Map<String, String> environment,
  ) async {
    final ProcessResult result;
    try {
      result = await _run(executable, arguments, environment: environment);
    } on ProcessException {
      throw DVBackupException(
          '$executable is not installed here. It comes with the database '
          "server's client tools (postgresql-client or mysql-client).");
    }
    if (result.exitCode != 0) {
      final String error = '${result.stderr}'.trim().split('\n').take(3).join(' ');
      throw DVBackupException('$executable failed: $error');
    }
    return '${result.stdout}';
  }

  static String _hashFile(File file) =>
      sha256.convert(file.readAsBytesSync()).toString();

  static void _deleteFile(String path) {
    final File file = File(path);
    if (file.existsSync()) file.deleteSync();
  }
}
