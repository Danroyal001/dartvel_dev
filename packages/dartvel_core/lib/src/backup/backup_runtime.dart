/// Backups on a running server: where they are kept, the schedule that takes
/// them, the settings Studio changes, and a staged restore switched in at
/// start.
///
/// The generated backend wires it: `dartvel.backup` from `pubspec.yaml` is
/// [DVBackupRuntime.configure]d, a staged restore is switched in before the
/// database is opened, and the process that ticks the schedules takes the
/// backups. Studio's Backups screen reads and drives the same runtime.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../database/adapter.dart';
import '../database/connection.dart';
import '../admin/studio_platforms.dart' show dvStudioSaveSetting, dvStudioSetting;
import '../dv.dart' show DV;
import '../scheduling/scheduler.dart' show DVScheduleLease, DVScheduledFailure, DVScheduler;
import '../storage/adapters.dart' show DVFileStorageAdapter, DVMemoryFileStorageAdapter;
import '../storage/local_io.dart' show DVLocalFileStorageAdapter;
import 'backups.dart';

/// The server's backups.
abstract final class DVBackupRuntime {
  /// The key Studio keeps its backup settings under, in its settings
  /// (`dartvel_studio_settings`).
  static const String settingsKey = 'backup.settings';

  static DVBackupSettings _defaults = const DVBackupSettings();
  static String? _configuredDirectory;
  static DVDatabaseConnection? _connection;
  static DVDatabaseAdapter? _database;
  static Map<String, String> _environment = Platform.environment;
  static DVFileStorageAdapter? Function() _files = _configuredFiles;
  static bool _installed = false;

  /// Where a backup is going on right now, so two are never taken at once.
  static Future<Object?>? _busy;

  /// The variable that moves the backups folder.
  static const String directoryVariable = 'DARTVEL_BACKUP_DIR';

  static DVFileStorageAdapter? _configuredFiles() {
    final DVFileStorageAdapter adapter = DV.FileStorage.adapter;
    // The process-local default holds nothing a restart keeps, so there is
    // nothing of it worth a backup.
    return adapter is DVMemoryFileStorageAdapter ? null : adapter;
  }

  /// `dartvel.backup` from `pubspec.yaml`, as the generated backend writes
  /// it: the settings, and the folder (relative to the data folder).
  static void configure({
    DVBackupSettings settings = const DVBackupSettings(),
    String? directory,
  }) {
    _defaults = settings;
    _configuredDirectory = directory;
  }

  /// The settings `pubspec.yaml` declared.
  static DVBackupSettings get configured => _defaults;

  /// Where backups are kept: `DARTVEL_BACKUP_DIR`; else `dartvel.backup.
  /// directory`, inside the data folder when relative; else `backups` in the
  /// data folder. The data folder is `DARTVEL_DATA_DIR`, else the folder the
  /// SQLite file is in, else `dartvel_data` in the working directory.
  static String directoryFor({
    DVDatabaseConnection? connection,
    Map<String, String>? environment,
  }) {
    final Map<String, String> env = environment ?? _environment;
    final String? moved = env[directoryVariable]?.trim();
    if (moved != null && moved.isNotEmpty) return moved;
    final String? dataVariable = env['DARTVEL_DATA_DIR']?.trim();
    final String data = dataVariable != null && dataVariable.isNotEmpty
        ? dataVariable
        : connection?.engine == DVDatabaseEngine.sqlite
            ? p.dirname(p.absolute(connection!.database))
            : p.join(Directory.current.path, 'dartvel_data');
    final String? configured = _configuredDirectory;
    if (configured == null || configured.isEmpty) return p.join(data, 'backups');
    return p.isAbsolute(configured) ? configured : p.join(data, configured);
  }

  /// Switches in a restore Studio staged, before anything opens the
  /// database. Returns the backup it put back, or null. A failure is printed
  /// and the server starts on the data it has: a restore that cannot finish
  /// is not a reason to be down.
  static Future<String?> finishPendingRestore({
    DVDatabaseConnection? connection,
    Map<String, String>? environment,
  }) async {
    final DVBackups backups = DVBackups(
      directory: directoryFor(connection: connection, environment: environment),
      database: connection,
      // Files in a folder are switched here; a bucket was written when the
      // restore was staged.
      files: null,
    );
    if (backups.pendingRestore == null) return null;
    try {
      final String? id = await _withFolderFiles(backups).applyPendingRestore();
      stdout.writeln('dartvel: restored backup $id');
      return id;
    } on Object catch (error) {
      stderr.writeln('dartvel: the staged restore did not finish: $error');
      return null;
    }
  }

  /// The local files folder a staged restore names, so the switch at start
  /// does not need the application's own storage set up yet.
  static DVBackups _withFolderFiles(DVBackups backups) {
    final File staged = File(p.join(backups.directory, 'pending-restore.json'));
    final Object? json = jsonDecode(staged.readAsStringSync());
    final Object? root = json is Map ? json['filesRoot'] : null;
    return DVBackups(
      directory: backups.directory,
      database: backups.database,
      files: root is String ? DVLocalFileStorageAdapter(root: root) : null,
    );
  }

  /// Called by the generated backend once its stores are open.
  static void install({
    DVDatabaseConnection? connection,
    DVDatabaseAdapter? database,
    Map<String, String>? environment,
    DVFileStorageAdapter? Function()? files,
  }) {
    _connection = connection;
    _database = database;
    if (environment != null) _environment = environment;
    if (files != null) _files = files;
    _installed = true;
  }

  /// Whether [install] has run: whether this process can back up.
  static bool get isInstalled => _installed;

  /// The backups of this server, over `DV.FileStorage` as it is now.
  static Future<DVBackups> backups() async => DVBackups(
    directory: directoryFor(connection: _connection),
    database: _connection,
    files: _files(),
    settings: await settings(),
  );

  /// The settings in force: what Studio saved, else what `pubspec.yaml` says.
  static Future<DVBackupSettings> settings() async {
    final DVDatabaseAdapter? database = _database;
    if (database == null) return _defaults;
    try {
      final Object? saved = await dvStudioSetting(database, settingsKey);
      if (saved == null) return _defaults;
      return DVBackupSettings.fromConfig(saved);
    } on Object {
      return _defaults;
    }
  }

  /// Saves [settings] over what `pubspec.yaml` says. Throws
  /// [FormatException] for settings that do not parse.
  static Future<DVBackupSettings> saveSettings(Map<String, Object?> json) async {
    final DVBackupSettings settings = DVBackupSettings.fromConfig(<String, Object?>{
      'schedule': json['schedule'],
      'keep': json['keep'],
      'max_age_days': json['maxAgeDays'],
      'enabled': json['enabled'],
    });
    final DVDatabaseAdapter? database = _database;
    if (database == null) {
      throw const FormatException(
          'This server has no database to keep the settings in.');
    }
    await dvStudioSaveSetting(database, settingsKey, <String, Object?>{
      'schedule': settings.schedule,
      'keep': settings.keep,
      if (settings.maxAge != null) 'max_age_days': settings.maxAge!.inDays,
      'enabled': settings.enabled,
    });
    return settings;
  }


  /// Takes a backup, checks that it restores, and removes what the settings
  /// no longer keep. One at a time: a second call waits for the first.
  static Future<DVBackupSnapshot> backUpNow() => _one(() async {
    final DVBackups backups = await DVBackupRuntime.backups();
    final DVBackupSnapshot snapshot = await backups.create();
    await backups.verify(snapshot.id);
    await backups.prune();
    return snapshot;
  });

  /// Checks backup [id]; one operation at a time, like [backUpNow].
  static Future<DVBackupCheck> verify(String id) =>
      _one(() async => (await backups()).verify(id));

  /// Stages backup [id] to be put back when the server next starts. Files in
  /// a bucket are written back now; a files folder and the database switch
  /// at the start.
  static Future<DVBackupRestore> stageRestore(String id) => _one(() async {
    final DVBackups backups = await DVBackupRuntime.backups();
    final DVBackupRestore restore = await backups.restore(id, switchNow: false);
    _recordFilesRoot(backups);
    return restore;
  });

  /// Writes the files folder into the staged restore, for the switch at start.
  static void _recordFilesRoot(DVBackups backups) {
    final DVFileStorageAdapter? files = backups.files;
    if (files is! DVLocalFileStorageAdapter) return;
    final String root = p.normalize(p.absolute(files.root));
    final File staged = File(p.join(backups.directory, 'pending-restore.json'));
    final Map<String, Object?> json =
        (jsonDecode(staged.readAsStringSync()) as Map).cast<String, Object?>();
    json['filesRoot'] = root;
    staged.writeAsStringSync(jsonEncode(json), flush: true);
  }

  static Future<T> _one<T>(Future<T> Function() run) async {
    while (_busy != null) {
      try {
        await _busy;
      } on Object {
        // The other call's failure is the other caller's.
      }
    }
    final Future<T> running = run();
    _busy = running;
    try {
      return await running;
    } finally {
      _busy = null;
    }
  }

  /// Whether the server can be restarted from Studio: it runs under a
  /// supervisor that starts it again (systemd sets `INVOCATION_ID`).
  static bool get canRestart =>
      (_environment['INVOCATION_ID'] ?? '').isNotEmpty ||
      _environment['DARTVEL_RESTARTABLE'] == '1';

  /// The name the scheduled backup runs under, and claims its lease with.
  static const String scheduledTask = 'dartvel.backup';

  static final Expando<String> _registered = Expando<String>('backup schedule');

  /// A scheduler for the scheduled backup, or null where backups are not
  /// installed. [syncSchedule] puts the schedule in force on it; call it
  /// before each tick ([startSchedules] does).
  ///
  /// [lease] is claimed for each occurrence, so a deployment with several
  /// processes ticking takes one backup.
  static DVScheduler? schedules({
    DateTime Function()? clock,
    DVScheduleLease? lease,
    void Function(DVScheduledFailure failure)? onFailure,
  }) {
    if (!_installed) return null;
    return DVScheduler(clock: clock, lease: lease, onFailure: onFailure);
  }

  /// Puts the schedule in force -- what Studio saved, in whichever process,
  /// else `pubspec.yaml` -- on [scheduler], replacing a different one. A
  /// schedule that changed counts from now, so a time that has already
  /// passed today waits for tomorrow.
  static Future<void> syncSchedule(DVScheduler scheduler, {DateTime? now}) async {
    final DVBackupSettings current = await settings();
    final String? wanted = current.enabled ? current.schedule : null;
    if (_registered[scheduler] == (wanted ?? '')) return;
    scheduler.unregister(scheduledTask);
    if (wanted != null) {
      scheduler.register(scheduledTask, wanted, () async {
        await backUpNow();
      }, after: now ?? DateTime.now());
    }
    _registered[scheduler] = wanted ?? '';
  }

  /// The scheduled backup, run every [every] in the process that ticks the
  /// schedules. Each backup is checked by a restore and followed by pruning.
  static Timer? startSchedules({
    Duration every = const Duration(seconds: 20),
    DateTime Function()? clock,
    DVScheduleLease? lease,
    void Function(DVScheduledFailure failure)? onFailure,
  }) {
    final DVScheduler? scheduler = schedules(
      clock: clock,
      lease: lease,
      onFailure: onFailure ??
          (DVScheduledFailure failure) => stderr
              .writeln('dartvel: the scheduled backup failed: ${failure.error}'),
    );
    if (scheduler == null) return null;
    return scheduler.tickEvery(every, before: () => syncSchedule(scheduler, now: (clock ?? DateTime.now)()));
  }

  /// Forgets everything, for tests.
  static void resetForTest() {
    _defaults = const DVBackupSettings();
    _configuredDirectory = null;
    _connection = null;
    _database = null;
    _environment = Platform.environment;
    _files = _configuredFiles;
    _installed = false;
    _busy = null;
  }
}
