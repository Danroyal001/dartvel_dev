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
import '../database/records.dart';
import '../dv.dart' show DV;
import '../scheduling/cron.dart' show DVCronSchedule;
import '../scheduling/scheduler.dart' show DVScheduleLease;
import '../storage/adapters.dart' show DVFileStorageAdapter, DVMemoryFileStorageAdapter;
import '../storage/local_io.dart' show DVLocalFileStorageAdapter;
import 'backups.dart';

/// The collection Studio's changes to the backup settings are kept in.
const String dvBackupSettingsTable = 'dartvel_backup_settings';

const DVRecordShape _settingsShape = DVRecordShape(
  collection: dvBackupSettingsTable,
  key: 'id',
  fields: <String, DVFieldType>{
    'id': DVFieldType.text,
    'document': DVFieldType.text,
  },
);

/// The server's backups.
abstract final class DVBackupRuntime {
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
      final DVRecordAdapter records = DVRecordAdapter.over(database);
      await records.ensure(_settingsShape);
      final List<Map<String, Object?>> rows = await records.find(
        dvBackupSettingsTable,
        where: DVFilter.equals('id', 'settings'),
      );
      if (rows.isEmpty) return _defaults;
      return DVBackupSettings.fromConfig(
          jsonDecode('${rows.first['document']}'));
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
    final DVRecordAdapter records = DVRecordAdapter.over(database);
    await records.ensure(_settingsShape);
    final String document = jsonEncode(<String, Object?>{
      'schedule': settings.schedule,
      'keep': settings.keep,
      if (settings.maxAge != null) 'max_age_days': settings.maxAge!.inDays,
      'enabled': settings.enabled,
    });
    final int changed = await records.update(
      dvBackupSettingsTable,
      <String, Object?>{'document': document},
      where: DVFilter.equals('id', 'settings'),
    );
    if (changed == 0) {
      await records.insert(dvBackupSettingsTable,
          <String, Object?>{'id': 'settings', 'document': document});
    }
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

  /// The scheduled backup, checked every [every]: a backup is taken when an
  /// occurrence of the schedule in force has passed since the last check.
  /// [lease] claims each occurrence so two processes take one backup.
  static Timer? startSchedules({
    Duration every = const Duration(seconds: 20),
    DateTime Function()? clock,
    DVScheduleLease? lease,
    void Function(Object error)? onFailure,
  }) {
    if (!_installed) return null;
    final DateTime Function() now = clock ?? DateTime.now;
    DateTime last = now();
    return Timer.periodic(every, (Timer _) {
      unawaited(() async {
        final DateTime at = now();
        final DateTime from = last;
        last = at;
        try {
          await tick(from: from, to: at, lease: lease);
        } on Object catch (error) {
          onFailure?.call(error);
          stderr.writeln('dartvel: the scheduled backup failed: $error');
        }
      }());
    });
  }

  /// Takes the scheduled backup when an occurrence fell after [from] and no
  /// later than [to]. Returns it, or null when none was due.
  static Future<DVBackupSnapshot?> tick({
    required DateTime from,
    required DateTime to,
    DVScheduleLease? lease,
  }) async {
    final DVBackupSettings current = await settings();
    if (!current.enabled) return null;
    final DateTime? due = DVCronSchedule.parse(current.schedule).nextAfter(from);
    if (due == null || due.isAfter(to)) return null;
    if (lease != null && !await lease.claim('dartvel.backup', due)) return null;
    return backUpNow();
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
