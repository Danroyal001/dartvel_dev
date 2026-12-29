// `dartvel backup create | list | verify | restore | prune`, run the way an
// operator runs it in a project or beside a web-server binary.
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_cli/src/commands/backup_command.dart';
import 'package:dartvel_core/dartvel.dart'
    show DVLocalFileStorageAdapter, SqliteDVDatabaseAdapter;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Future<List<String>> rows(String file) async {
  final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(file);
  try {
    return <String>[
      for (final Map<String, Object?> row
          in await db.query('SELECT * FROM notes ORDER BY id'))
        jsonEncode(row),
    ];
  } finally {
    db.close();
  }
}

void main() {
  late Directory root;
  late List<String> lines;
  late String database;
  late String files;

  DVBackupCli cli({String? answer, bool interactive = false}) => DVBackupCli(
        root: root.path,
        environment: const <String, String>{},
        out: lines.add,
        interactive: interactive,
        readLine: () => answer,
      );

  setUp(() async {
    root = Directory.systemTemp.createTempSync('dartvel_backup_cli_');
    lines = <String>[];
    database = p.join(root.path, 'dartvel_data', 'data.db');
    files = p.join(root.path, 'uploads');
    File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('''
name: notes_app
dartvel:
  database:
    provider: sqlite
    path: dartvel_data/data.db
  backup:
    files: uploads
    keep: 3
''');
    Directory(p.dirname(database)).createSync(recursive: true);
    final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(database);
    await db.execute('CREATE TABLE notes (id INTEGER PRIMARY KEY, body TEXT)');
    await db.execute("INSERT INTO notes (body) VALUES ('first'), ('second')");
    db.close();
    await DVLocalFileStorageAdapter(root: files)
        .put('photos/cat.jpg', List<int>.filled(300, 7));
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('create, list, verify, then restore puts the data back', () async {
    final List<String> before = await rows(database);
    expect(await cli().create(), 0, reason: lines.join('\n'));
    expect(lines.join('\n'), contains('1 file'));

    lines.clear();
    expect(await cli().list(), 0);
    final RegExp id = RegExp(r'\d{8}T\d{9}Z');
    final String taken = id.firstMatch(lines.join('\n'))!.group(0)!;

    lines.clear();
    expect(await cli().verify('latest'), 0, reason: lines.join('\n'));
    expect(lines.join('\n'), contains('restores'));

    final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(database);
    await db.execute('DELETE FROM notes');
    db.close();
    File(p.join(files, 'photos', 'cat.jpg')).deleteSync();

    lines.clear();
    expect(await cli().restore(taken, yes: true), 0, reason: lines.join('\n'));
    expect(await rows(database), before);
    expect(File(p.join(files, 'photos', 'cat.jpg')).lengthSync(), 300);
  });

  test('restore asks first, and refuses without a terminal or --yes', () async {
    await cli().create();
    final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(database);
    await db.execute("INSERT INTO notes (body) VALUES ('kept')");
    db.close();

    lines.clear();
    expect(await cli().restore('latest'), isNot(0));
    expect(lines.join('\n'), contains('--yes'));
    expect((await rows(database)).length, 3);

    lines.clear();
    expect(await cli(answer: 'n', interactive: true).restore('latest'), isNot(0));
    expect((await rows(database)).length, 3);

    expect(await cli(answer: 'y', interactive: true).restore('latest'), 0);
    expect((await rows(database)).length, 2);
  });

  test('a tampered backup fails verify with a non-zero exit', () async {
    await cli().create();
    final Directory backups = Directory(p.join(root.path, 'dartvel_data', 'backups'));
    final File copy = backups
        .listSync(recursive: true)
        .whereType<File>()
        .firstWhere((File f) => f.path.endsWith('cat.jpg'));
    copy.writeAsBytesSync(<int>[1, 2, 3]);
    lines.clear();
    expect(await cli().verify('latest'), isNot(0));
    expect(lines.join('\n'), contains('photos/cat.jpg'));
  });

  test('prune keeps what dartvel.backup.keep says', () async {
    for (int i = 0; i < 5; i++) {
      await cli().create();
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    lines.clear();
    expect(await cli().prune(), 0);
    lines.clear();
    await cli().list();
    expect(RegExp(r'\d{8}T\d{9}Z').allMatches(lines.join('\n')).length, 3);
  });

  test('no database and no files is said plainly, not a stack trace', () async {
    File(p.join(root.path, 'pubspec.yaml'))
        .writeAsStringSync('name: empty_app\n');
    File(database).deleteSync();
    lines.clear();
    expect(await cli().create(), isNot(0));
    expect(lines.join('\n'), contains('nothing to back up'));
  });
}
