@DVCommand.group(name: 'backup', description: "Back up and restore the application's database and files.")
library;

import 'dart:io';

import 'package:dartvel_core/dartvel.dart'
    show
        DVBackupCheck,
        DVBackupException,
        DVBackupRuntime,
        DVBackupSettings,
        DVBackupSnapshot,
        DVBackups,
        DVCommand,
        DVDatabaseConnection,
        DVDatabaseEngine,
        DVLocalFileStorageAdapter;
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../utils/logger.dart';
import 'db_command.dart' show dvDatabaseSettings;
import 'dv_command_adapter.dart';

/// `dartvel backup`: its subcommands are @DVCommand functions, registered
/// from the generated table.
class BackupCommand extends DVCommandGroupAdapter {
  BackupCommand()
      : super(
          'backup',
          "Back up and restore the application's database and files.",
          <String>[
            'backup create',
            'backup list',
            'backup verify',
            'backup restore',
            'backup prune',
          ].map(dvGeneratedCommand),
        );
}

/// The operations behind `dartvel backup`, apart from argument parsing.
///
/// The database is `--database` (a SQLite file), else `DATABASE_URL`, else
/// the SQLite file `dartvel.database` names -- the same one `dartvel admin`
/// and the server use. The files are `--files`, else `dartvel.backup.files`:
/// the folder `DV.FileStorage` keeps them in. Backups go where the server
/// keeps its own (`--directory`, else `DARTVEL_BACKUP_DIR`, else
/// `dartvel.backup.directory`, else `backups` beside the SQLite file), so
/// the command and Studio list the same backups.
class DVBackupCli {
  DVBackupCli({
    String? root,
    Map<String, String>? environment,
    void Function(String line)? out,
    this.interactive,
    String? Function()? readLine,
  })  : _root = root,
        _environment = environment ?? Platform.environment,
        _out = out ?? Logger.log,
        _readLine = readLine ?? stdin.readLineSync;

  final String? _root;
  final Map<String, String> _environment;
  final void Function(String line) _out;
  final String? Function() _readLine;

  /// Whether a restore may be confirmed at a prompt; whether stdin is a
  /// terminal when null.
  final bool? interactive;

  String get root => _root ?? Directory.current.path;

  Map<Object?, Object?> _backupConfig() {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return const <Object?, Object?>{};
    final Object? doc = loadYaml(pubspec.readAsStringSync());
    final Object? dartvel = doc is Map ? doc['dartvel'] : null;
    final Object? backup = dartvel is Map ? dartvel['backup'] : null;
    return backup is Map ? backup : const <Object?, Object?>{};
  }

  /// The backups of this project, or null after saying why there are none.
  DVBackups? _open({String? database, String? files, String? directory}) {
    final Map<Object?, Object?> config = _backupConfig();
    final DVBackupSettings settings;
    try {
      settings = DVBackupSettings.fromConfig(config);
    } on FormatException catch (error) {
      _out(error.message);
      return null;
    }

    DVDatabaseConnection? connection;
    if (database != null && database.trim().isNotEmpty) {
      connection = DVDatabaseConnection(
        engine: DVDatabaseEngine.sqlite,
        database: p.isAbsolute(database) ? database : p.join(root, database),
      );
    } else {
      try {
        connection = DVDatabaseConnection.fromEnvironment(_environment);
      } on FormatException catch (error) {
        _out('DATABASE_URL cannot be read: ${error.message}');
        return null;
      }
      if (connection == null) {
        final ({String provider, String path}) declared = dvDatabaseSettings(root);
        if (declared.provider == 'sqlite') {
          connection = DVDatabaseConnection(
            engine: DVDatabaseEngine.sqlite,
            database: p.isAbsolute(declared.path)
                ? declared.path
                : p.join(root, declared.path),
          );
        } else {
          _out('dartvel.database uses ${declared.provider}, and DATABASE_URL '
              'is not set, so there is no connection to back up. Set '
              'DATABASE_URL.');
          return null;
        }
      }
    }
    if (connection.engine == DVDatabaseEngine.sqlite &&
        !File(connection.database).existsSync()) {
      connection = null;
    }

    final String? folder = files ?? (config['files'] as Object?)?.toString();
    final String? filesRoot = folder == null || folder.isEmpty
        ? null
        : (p.isAbsolute(folder) ? folder : p.join(root, folder));

    final String where = _directoryFor(directory, config, connection);
    return DVBackups(
      directory: where,
      database: connection,
      files: filesRoot == null ? null : DVLocalFileStorageAdapter(root: filesRoot),
      settings: settings,
    );
  }

  /// Where backups are kept: --directory; DARTVEL_BACKUP_DIR; dartvel.backup.
  /// directory (inside the data folder when relative, as the server reads
  /// it); else `backups` in the data folder: DARTVEL_DATA_DIR, else the
  /// folder the SQLite file is in, which is where a web-server binary keeps
  /// its own.
  String _directoryFor(String? directory, Map<Object?, Object?> config,
      DVDatabaseConnection? connection) {
    String inProject(String path) =>
        p.isAbsolute(path) ? path : p.join(root, path);
    if (directory != null && directory.isNotEmpty) return inProject(directory);
    final String? moved = _environment[DVBackupRuntime.directoryVariable]?.trim();
    if (moved != null && moved.isNotEmpty) return moved;
    final String? dataVariable = _environment['DARTVEL_DATA_DIR']?.trim();
    final String data = dataVariable != null && dataVariable.isNotEmpty
        ? dataVariable
        : p.dirname(connection?.engine == DVDatabaseEngine.sqlite
            ? connection!.database
            : inProject(dvDatabaseSettings(root).path));
    final Object? configured = config['directory'];
    if (configured != null && '$configured'.isNotEmpty) {
      return p.isAbsolute('$configured')
          ? '$configured'
          : p.join(data, '$configured');
    }
    return p.join(data, 'backups');
  }

  static String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  static String _contents(DVBackupSnapshot s) {
    final String db = s.database == null ? 'no database' : '${s.database!.engine.name} database';
    final int count = s.files.length;
    return '$db, $count file${count == 1 ? '' : 's'}, ${_size(s.size)}';
  }

  /// `dartvel backup create`.
  Future<int> create({String? database, String? files, String? directory}) =>
      _guard(() async {
        final DVBackups? backups =
            _open(database: database, files: files, directory: directory);
        if (backups == null) return 1;
        if (backups.database == null && backups.files == null) {
          _out('There is nothing to back up: no database file exists yet and '
              'no files folder is set (dartvel.backup.files or --files).');
          return 1;
        }
        final DVBackupSnapshot snapshot = await backups.create();
        _out('Backed up ${snapshot.id}: ${_contents(snapshot)}.');
        _out('Kept in ${p.join(backups.directory, snapshot.id)}');
        return 0;
      });

  /// `dartvel backup list`.
  Future<int> list({String? database, String? files, String? directory}) =>
      _guard(() async {
        final DVBackups? backups =
            _open(database: database, files: files, directory: directory);
        if (backups == null) return 1;
        final List<DVBackupSnapshot> all = await backups.list();
        if (all.isEmpty) {
          _out('No backups in ${backups.directory} yet. Take one with '
              '`dartvel backup create`.');
          return 0;
        }
        for (final DVBackupSnapshot s in all) {
          _out('${s.id}  ${s.createdAt.toIso8601String()}  ${_contents(s)}');
        }
        final DateTime? verified = backups.lastVerifiedRestore;
        _out(verified == null
            ? 'No backup has been checked yet: run `dartvel backup verify latest`.'
            : 'Last checked restore: ${verified.toIso8601String()}');
        final String? pending = backups.pendingRestore;
        if (pending != null) {
          _out('Backup $pending is staged to be put back when the server next '
              'starts.');
        }
        return 0;
      });

  /// `dartvel backup verify`.
  Future<int> verify(String id,
          {String? database, String? files, String? directory}) =>
      _guard(() async {
        final DVBackups? backups =
            _open(database: database, files: files, directory: directory);
        if (backups == null) return 1;
        final String resolved = await backups.resolve(id);
        final DVBackupCheck check = await backups.verify(resolved);
        if (check.ok) {
          _out('Backup $resolved is whole and restores.');
          return 0;
        }
        _out('Backup $resolved cannot be trusted:');
        for (final String problem in check.problems) {
          _out('  $problem');
        }
        return 1;
      });

  /// `dartvel backup restore`.
  Future<int> restore(String id,
          {bool yes = false,
          bool nextStart = false,
          String? database,
          String? files,
          String? directory}) =>
      _guard(() async {
        final DVBackups? backups =
            _open(database: database, files: files, directory: directory);
        if (backups == null) return 1;
        final String resolved = await backups.resolve(id);
        if (!yes) {
          final bool canAsk = interactive ?? stdin.hasTerminal;
          if (!canAsk) {
            _out('Restoring replaces the live database and files with backup '
                '$resolved. Pass --yes to do it without a prompt.');
            return 1;
          }
          _out('Restore backup $resolved over the live database and files? '
              'What is live now is kept beside it as before-restore. [y/N]');
          final String answer = (_readLine() ?? '').trim().toLowerCase();
          if (answer != 'y' && answer != 'yes') {
            _out('Nothing was restored.');
            return 1;
          }
        }
        final restore = await backups.restore(resolved, switchNow: !nextStart);
        _out(restore.switched
            ? 'Restored backup $resolved. What was live is kept beside it as '
                'before-restore. Start the server again if it was running.'
            : 'Backup $resolved is checked and staged. It is put back when '
                'the server next starts.');
        return 0;
      });

  /// `dartvel backup prune`.
  Future<int> prune({String? database, String? files, String? directory}) =>
      _guard(() async {
        final DVBackups? backups =
            _open(database: database, files: files, directory: directory);
        if (backups == null) return 1;
        final List<String> removed = await backups.prune();
        _out(removed.isEmpty
            ? 'Nothing to remove: keeping up to ${backups.settings.keep} backups.'
            : 'Removed ${removed.length} old backup${removed.length == 1 ? '' : 's'}: '
                '${removed.join(', ')}');
        return 0;
      });

  Future<int> _guard(Future<int> Function() run) async {
    try {
      return await run();
    } on DVBackupException catch (error) {
      _out(error.message);
      return 1;
    }
  }
}

@DVCommand(
  name: 'backup create',
  description: 'Back up the database and every stored file now.',
  invocation: 'dartvel backup create',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _backupCreate({
  @DVCommand.option(help: 'The SQLite file to back up, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in, when dartvel.backup.files does not say.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await DVBackupCli().create(database: database, files: files, directory: directory);
}

@DVCommand(
  name: 'backup list',
  description: 'List the backups, newest first, and when one last restored cleanly.',
  invocation: 'dartvel backup list',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _backupList({
  @DVCommand.option(help: 'The SQLite file, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await DVBackupCli().list(database: database, files: files, directory: directory);
}

@DVCommand(
  name: 'backup verify',
  description: 'Check every byte of a backup and restore its database into a throwaway copy.',
  invocation: 'dartvel backup verify <backup|latest>',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _backupVerify(
  List<String> backup, {
  @DVCommand.option(help: 'The SQLite file, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await DVBackupCli().verify(
      backup.isEmpty ? 'latest' : backup.first,
      database: database, files: files, directory: directory);
}

@DVCommand(
  name: 'backup restore',
  description: 'Put a backup back: restored beside the live data, checked, then switched in.',
  invocation: 'dartvel backup restore <backup|latest> [--yes]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _backupRestore(
  List<String> backup, {
  @DVCommand.option(negatable: false, help: 'Restore without asking.') bool yes = false,
  @DVCommand.option(negatable: false, help: 'Stage the restore and let the server switch it in when it next starts, for a server that is running.') bool nextStart = false,
  @DVCommand.option(help: 'The SQLite file, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await DVBackupCli().restore(
      backup.isEmpty ? 'latest' : backup.first,
      yes: yes, nextStart: nextStart,
      database: database, files: files, directory: directory);
}

@DVCommand(
  name: 'backup prune',
  description: 'Remove the backups dartvel.backup.keep and max_age_days no longer keep.',
  invocation: 'dartvel backup prune',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _backupPrune({
  @DVCommand.option(help: 'The SQLite file, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await DVBackupCli().prune(database: database, files: files, directory: directory);
}

@DVCommand(
  name: 'db backup',
  description: 'Back up the database and every stored file now (the same as dartvel backup create).',
  invocation: 'dartvel db backup',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _dbBackup({
  @DVCommand.option(help: 'The SQLite file to back up, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in, when dartvel.backup.files does not say.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await DVBackupCli().create(database: database, files: files, directory: directory);
}

@DVCommand(
  name: 'db restore',
  description: 'Put a backup back (the same as dartvel backup restore).',
  invocation: 'dartvel db restore <backup|latest> [--yes]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _dbRestore(
  List<String> backup, {
  @DVCommand.option(negatable: false, help: 'Restore without asking.') bool yes = false,
  @DVCommand.option(negatable: false, help: 'Stage the restore and let the server switch it in when it next starts.') bool nextStart = false,
  @DVCommand.option(help: 'The SQLite file, when it is not the one dartvel.database names.') String? database,
  @DVCommand.option(help: 'The folder DV.FileStorage keeps files in.') String? files,
  @DVCommand.option(help: 'Where backups are kept.') String? directory,
}) async {
  exitCode = await DVBackupCli().restore(
      backup.isEmpty ? 'latest' : backup.first,
      yes: yes, nextStart: nextStart,
      database: database, files: files, directory: directory);
}
