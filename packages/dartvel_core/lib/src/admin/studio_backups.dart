/// What Studio's Backups screen shows: the backups this server keeps, the
/// schedule and how many are kept, when one last restored cleanly, and a
/// restore waiting for the next start.
///
/// One shape for the API and the server-rendered document, so the page a
/// reader finds text in before the app has painted says what the app says.
library;

import '../backup/backup_runtime.dart';
import '../backup/backups.dart';

/// The Backups screen's data, or one that says why there is none.
Future<Map<String, Object?>> dvStudioBackupsReport() async {
  if (!DVBackupRuntime.isInstalled) {
    return const <String, Object?>{
      'available': false,
      'reason':
          'This server was built without backups. Rebuild it with this '
          'version of Dartvel to back up from here.',
    };
  }
  final DVBackups backups = await DVBackupRuntime.backups();
  final DVBackupSettings settings = backups.settings;
  final DateTime? verified = backups.lastVerifiedRestore;
  return <String, Object?>{
    'available': true,
    'directory': backups.directory,
    'hasDatabase': backups.database != null,
    'hasFiles': backups.files != null,
    'settings': settings.toJson(),
    'lastVerifiedRestore': verified?.toIso8601String(),
    'pendingRestore': backups.pendingRestore,
    'canRestart': DVBackupRuntime.canRestart,
    'backups': <Object?>[
      for (final DVBackupSnapshot s in await backups.list())
        <String, Object?>{
          'id': s.id,
          'createdAt': s.createdAt.toIso8601String(),
          'size': s.size,
          'database': s.database?.engine.name,
          'files': s.files.length,
        },
    ],
  };
}

/// [bytes] as a person reads a size.
String dvBackupSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

/// What a backup holds, in words: `database and 12 files`.
String dvBackupContents(Map<Object?, Object?> backup) {
  final int files = (backup['files'] as num?)?.toInt() ?? 0;
  final String count = '$files file${files == 1 ? '' : 's'}';
  if (backup['database'] == null) return count;
  return files == 0 ? 'Database' : 'Database and $count';
}

/// A schedule as a sentence, for the common shapes; the expression itself
/// otherwise.
String dvBackupScheduleText(String schedule) {
  final List<String> f = schedule.trim().split(RegExp(r'\s+'));
  if (f.length == 5 &&
      int.tryParse(f[0]) != null &&
      int.tryParse(f[1]) != null &&
      f[2] == '*' &&
      f[3] == '*') {
    final String time =
        '${f[1].padLeft(2, '0')}:${f[0].padLeft(2, '0')}';
    if (f[4] == '*') return 'Every day at $time (server time)';
    const List<String> days = <String>[
      'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday',
      'Saturday',
    ];
    final int? day = int.tryParse(f[4]);
    if (day != null && day >= 0 && day <= 7) {
      return 'Every ${days[day % 7]} at $time (server time)';
    }
  }
  if (f.length == 5 && int.tryParse(f[0]) != null && f.skip(1).every((String x) => x == '*')) {
    return 'Every hour at ${f[0].padLeft(2, '0')} minutes past';
  }
  return 'On the schedule "$schedule"';
}
