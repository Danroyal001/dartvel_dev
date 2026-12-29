@DVCommand.group(name: 'db', description: 'Manage the Dartvel database schemas, migrations, and seeding.')
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:file/local.dart';
import 'package:glob/glob.dart';
import 'package:dartvel_core/dartvel.dart'
    show
        DVCommand,
        DVDatabaseAdapter,
        DVDatabaseConnection,
        DVMySqlDatabaseAdapter,
        DVPostgresDatabaseAdapter,
        dvGeneratedSqlFor,
        dvIndexSql,
        DVDatabaseEngine,
        DVGeneratedSchemaReport,
        dvAddColumnFor,
        dvAddColumnSql,
        dvApplyGeneratedSchema,
        DVCreateTable,
        DVSchemaChange,
        DVSchemaClassifier,
        DVSchemaDeployGate,
        DVSchemaFinding,
        DVSchemaGateResult,
        DVSchemaOverride,
        DVSchemaPlan,
        DVSchemaPlanner,
        DVSchemaSnapshot,
        DVSchemaSnapshotTable,
        SqliteDVDatabaseAdapter;
import 'package:path/path.dart' as p;

// Where they were defined before the server needed them too.
export 'package:dartvel_core/dartvel.dart' show dvAddColumnFor, dvAddColumnSql;
import 'package:yaml/yaml.dart';

import '../adoption/local_schema.dart';
import '../generators/annotation_args.dart';
import '../graph/module_mounts.dart';
import '../generators/primary_constructors.dart';
import '../utils/logger.dart';
import 'dv_command_adapter.dart';

class DbCommand extends Command<void> {
  @override
  final String name = 'db';
  @override
  final String description =
      'Manage the Dartvel database schemas, migrations, and seeding.';

  /// [root] is the project; null reads the working directory when the command
  /// runs. A test passes its own, because that directory is one value shared
  /// by every suite in the process.
  DbCommand({String? root}) {
    addSubcommand(DbMigrateSubcommand(root: root));
    addSubcommand(DbPushSubcommand(root: root));
    addSubcommand(DbPullSubcommand(root: root));
    addSubcommand(DbSeedSubcommand(root: root));
    // The spec's names for taking and putting back a backup; the same as
    // `dartvel backup create` and `dartvel backup restore`.
    addSubcommand(DVCommandAdapter(dvGeneratedCommand('db backup')));
    addSubcommand(DVCommandAdapter(dvGeneratedCommand('db restore')));
  }
}

Map<String, Object> _rootPreset(String? root) => <String, Object>{if (root != null) 'root': root};

/// `dartvel db migrate`, registered from the generated table.
class DbMigrateSubcommand extends DVCommandAdapter {
  DbMigrateSubcommand({String? root}) : super(dvGeneratedCommand('db migrate'), presets: _rootPreset(root));
}

/// `dartvel db push`, registered from the generated table.
class DbPushSubcommand extends DVCommandAdapter {
  DbPushSubcommand({String? root}) : super(dvGeneratedCommand('db push'), presets: _rootPreset(root));
}

/// `dartvel db pull`, registered from the generated table.
class DbPullSubcommand extends DVCommandAdapter {
  DbPullSubcommand({String? root}) : super(dvGeneratedCommand('db pull'), presets: _rootPreset(root));
}

/// `dartvel db seed`, registered from the generated table.
class DbSeedSubcommand extends DVCommandAdapter {
  DbSeedSubcommand({String? root}) : super(dvGeneratedCommand('db seed'), presets: _rootPreset(root));
}

@DVCommand(name: 'db migrate', description: 'Run pending database schema migrations.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _dbMigrate({
  @DVCommand.option(
    help: 'Which tenant the rows written before the tenant column '
        'existed belong to. Required to add that column to a table that '
        'already has rows, because without it they belong to nobody and '
        'every tenant sees an empty table.',
  )
  String? tenant,
  @DVCommand.option(
    negatable: false,
    help: 'Convert the columns an earlier release made TEXT to the type '
        'their model declares (BIGINT, DOUBLE PRECISION), so numbers order '
        'and compare as numbers. A change of column type is blocking: '
        'PostgreSQL rewrites the table, MySQL rebuilds it, SQLite copies '
        'it into a new one. Run it when that is acceptable.',
  )
  bool upgradeColumnTypes = false,
  @DVCommand.option(
    negatable: false,
    help: 'Add the tenant column and leave existing rows belonging to no '
        'tenant, which hides them. For a staging database or a table '
        'being emptied. Never the default.',
  )
  bool orphanExistingRows = false,
  @DVCommand.option(
    negatable: false,
    help: 'Print the class of every change -- instant, online or '
        'blocking -- and apply none of them.',
  )
  bool plan = false,
  @DVCommand.option(
    negatable: false,
    help: 'Plan and gate the migration as if running it, and apply '
        'nothing.',
  )
  bool dryRun = false,
  @DVCommand.option(
    allowed: <String>['snapshot'],
    help: 'Rehearse against a snapshot of production: its server, version, '
        'columns and row counts. Needs --dry-run or --plan.',
  )
  String? against,
  @DVCommand.option(
    help: 'The snapshot file for --against snapshot. Defaults to '
        '.dartvel/db/production.snapshot.json.',
  )
  String? snapshot,
  @DVCommand.option(
    negatable: false,
    help: 'This migration runs against production: a blocking change is '
        'refused without --allow-blocking (DV-SCHEMA-002).',
  )
  bool production = false,
  @DVCommand.option(
    valueHelp: 'reason',
    help: 'Run a blocking change against production anyway. The reason is '
        'required and is logged to .dartvel/db/schema_overrides.jsonl.',
  )
  String? allowBlocking,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    DartvelDbMigrate(
      root: root ?? Directory.current.path,
      tenant: tenant,
      upgradeColumnTypes: upgradeColumnTypes,
      orphanExistingRows: orphanExistingRows,
      planOnly: plan,
      dryRun: dryRun,
      against: against,
      snapshot: snapshot,
      production: production,
      allowBlocking: allowBlocking,
    ).run();

@DVCommand(name: 'db push', description: 'Push local schema changes directly to the database.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _dbPush({@DVCommand.option(fromHost: true) String? root}) => dvDbPush(root ?? Directory.current.path);

@DVCommand(
  name: 'db pull',
  description: 'Pull the remote database schema snapshot, or with --local print model '
      'suggestions from drift, isar and sqflite schemas.',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _dbPull({
  @DVCommand.option(
    negatable: false,
    help: 'Print @DVModel suggestions from the drift tables, isar '
        'collections and sqflite CREATE TABLE statements under lib/. '
        'Suggestions are printed, never applied.',
  )
  bool local = false,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    dvDbPull(root ?? Directory.current.path, local: local);

@DVCommand(name: 'db seed', description: 'Seed the database with test data.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _dbSeed({@DVCommand.option(fromHost: true) String? root}) => dvDbSeed(root ?? Directory.current.path);

/// The work behind `dartvel db migrate`, with the options it was given.
class DartvelDbMigrate {
  DartvelDbMigrate({
    required this.root,
    this.tenant,
    this.upgradeColumnTypes = false,
    this.orphanExistingRows = false,
    this.planOnly = false,
    this.dryRun = false,
    this.against,
    this.snapshot,
    this.production = false,
    this.allowBlocking,
  });

  final String root;
  final String? tenant;
  final bool upgradeColumnTypes;
  final bool orphanExistingRows;
  final bool planOnly;
  final bool dryRun;
  final String? against;
  final String? snapshot;
  final bool production;
  final String? allowBlocking;

  /// Plans and gates the migration; true when it may go on to apply.
  Future<bool> _gate(String root) async {
    final String? reason = allowBlocking;
    if (!planOnly && !dryRun && !production) return true;

    DVSchemaSnapshot? snapshot;
    if (against != null) {
      final String named = this.snapshot ?? p.join('.dartvel', 'db', 'production.snapshot.json');
      final File file =
          File(p.isAbsolute(named) ? named : p.join(root, named));
      if (!file.existsSync()) {
        Logger.log(
          'No snapshot at ${file.path}. A rehearsal against a snapshot that '
          'is not there would be a rehearsal against an empty production.',
          isError: true,
        );
        exitCode = 1;
        return false;
      }
      try {
        snapshot = DVSchemaSnapshot.fromJson(
          jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
        );
      } on FormatException catch (error) {
        Logger.log('The snapshot at ${file.path} is not usable: $error',
            isError: true);
        exitCode = 1;
        return false;
      }
    }

    final DVSchemaPlan plan = await dvPlanMigration(root, against: snapshot);
    Logger.log(snapshot == null
        ? 'Migration plan:'
        : 'Migration plan against ${snapshot.provider} '
            '${snapshot.serverVersion}:');
    if (plan.steps.isEmpty) Logger.log('  nothing to change');
    for (final String line in plan.describe().trimRight().split('\n')) {
      if (line.isNotEmpty) Logger.log('  $line');
    }
    if (planOnly && !dryRun) return false;

    // A rehearsal against production's snapshot is gated as production.
    final DVSchemaGateResult result = const DVSchemaDeployGate().check(
      plan,
      production: production || snapshot != null,
      override: reason == null
          ? null
          : DVSchemaOverride(
              reason: reason,
              by: Platform.environment['USER'],
              at: DateTime.now().toUtc(),
            ),
    );
    for (final DVSchemaFinding finding in result.findings) {
      Logger.log('  $finding', isError: true);
    }
    if (!result.allowed) {
      exitCode = 1;
      return false;
    }
    final Map<String, Object?>? record = result.overrideRecord;
    if (record != null) {
      if (dryRun) {
        Logger.log('  The override would let this through; a dry run logs '
            'nothing.');
      } else {
        final File log = dvSchemaOverrideLog(root);
        log.parent.createSync(recursive: true);
        log.writeAsStringSync('${jsonEncode(record)}\n',
            mode: FileMode.append);
        Logger.log('  Blocking change overridden: "${record['reason']}", '
            'logged to ${p.relative(log.path, from: root)}.');
      }
    }
    if (dryRun) {
      Logger.log('Dry run: nothing applied.');
      return false;
    }
    return true;
  }

  Future<void> run() async {
    Logger.log('Running database migrations...');
    final bool rehearsing = planOnly || dryRun;
    if (against != null && !rehearsing) {
      // Rehearsing and applying are different requests; a flag that names a
      // snapshot should not quietly apply against the local database.
      Logger.log(
        '--against rehearses a migration; pass --dry-run or --plan with it.',
        isError: true,
      );
      exitCode = 1;
      return;
    }
    if (!await _gate(root)) return;
    final schema = discoverLocalSchema(root);
    writeLocalSchemaSnapshot(root, schema);

    // What actually happened, rather than a line per table found.
    //
    // This printed "[+] Migrated table: orders" for every model and
    // "Migration complete. N tables synced successfully" while touching no
    // database at all: it read a list of names and wrote a snapshot. The
    // statements existed -- one per model, correct, carrying the tenant
    // column -- and nothing anywhere called them.
    final bool orphan = orphanExistingRows;
    if (tenant != null && orphan) {
      Logger.log(
        'Pass --tenant or --orphan-existing-rows, not both: they are two '
        'different answers to the same question.',
        isError: true,
      );
      exitCode = 1;
      return;
    }

    final DVMigrationReport report = await dvApplyMigrations(
      root,
      tenant: tenant,
      orphanExistingRows: orphan,
      upgradeColumnTypes: upgradeColumnTypes,
    );

    if (report.skippedReason != null) {
      Logger.log('  Schema snapshot written for ${schema.tables.length} '
          'table(s).');
      Logger.log('  ! ${report.skippedReason}');
      return;
    }

    for (final String table in report.applied) {
      Logger.log('  [+] $table');
    }
    for (final String column in report.added) {
      Logger.log('  [+] $column (added to an existing table)');
    }
    for (final String index in report.indexes) {
      Logger.log('  [+] index $index');
    }
    for (final String key in report.foreignKeys) {
      Logger.log('  [+] foreign key $key');
    }
    for (final String column in report.upgraded) {
      Logger.log('  [~] $column converted from text to its declared type');
    }
    for (final String table in report.rekeyed) {
      Logger.log('  [~] $table keyed by tenant and id, so tenants may share ids');
    }
    for (final String failure in report.failedIndexes) {
      Logger.log('  ! index not made: $failure', isError: true);
    }
    for (final String failure in report.failedForeignKeys) {
      Logger.log('  ! foreign key not made: $failure', isError: true);
    }
    for (final String key in report.foreignKeysNotAdded) {
      Logger.log(
        '  ! $key: SQLite cannot add a foreign key to a table that exists; '
        'it is part of the table when the table is created.',
        isError: true,
      );
    }
    if (report.typeMismatches.isNotEmpty) {
      Logger.log(
        '  ! Declared as numbers, stored as text: '
        '${report.typeMismatches.join(', ')}. A number compared as text '
        'answers 9 > 10000. Run dartvel db migrate --upgrade-column-types.',
        isError: true,
      );
    }
    if (report.needsTenant.isNotEmpty) {
      // Nothing was altered on these. The application on the old code still
      // works, which is why this stops rather than going half way.
      Logger.log(
        'Not migrated: ${report.needsTenant.join(', ')}. These tables have '
        'rows and are gaining the tenant column, and rows written before it '
        'existed belong to no tenant -- a predicate on every read would hide '
        'every one of them from everybody, so the table would read as empty. '
        'Run again with --tenant <id> to say whose they are, or '
        '--orphan-existing-rows if they genuinely belong to nobody.',
        isError: true,
      );
      exitCode = 1;
      return;
    }
    if (report.applied.isEmpty) {
      Logger.log(
        'No tables to migrate: this project declares no @DVModel inputs, or '
        'they have not been generated yet. Run dartvel routes first.',
      );
      return;
    }
    Logger.log(
      'Migration complete. ${report.applied.length} table(s) created or '
      'already present.',
    );
  }
}

/// `dartvel db push`.
Future<void> dvDbPush(String root) async {
  Logger.log('Pushing local schemas to database...');
  final snapshot = localSchemaSnapshotFile(root);
  if (!snapshot.existsSync()) {
    Logger.log(
      '❌ No local schema snapshot found. Run `dartvel db migrate` first.',
      isError: true,
    );
    exitCode = 1;
    return;
  }
  final remote = remoteSchemaSnapshotFile(root);
  remote.parent.createSync(recursive: true);
  snapshot.copySync(remote.path);
  Logger.log('Pushed schema snapshot to ${p.relative(remote.path, from: root)}.');
}

/// `dartvel db pull`.
Future<void> dvDbPull(String root, {bool local = false}) async {
  if (local) {
    // Printed, never applied: see Adoption. A sensitive field is a
    // judgement about meaning, and a tool that wrote one in would guess.
    // ignore: avoid_print
    dvLocalSchemaReport(root).forEach(print);
    return;
  }
  Logger.log('Pulling remote schema...');
  final remote = remoteSchemaSnapshotFile(root);
  if (!remote.existsSync()) {
    Logger.log(
      '❌ No remote schema snapshot found at ${p.relative(remote.path, from: root)}.',
      isError: true,
    );
    exitCode = 1;
    return;
  }
  final pulled = pulledSchemaSnapshotFile(root);
  pulled.parent.createSync(recursive: true);
  remote.copySync(pulled.path);
  Logger.log('Pulled schema snapshot to ${p.relative(pulled.path, from: root)}.');
}

/// `dartvel db seed`.
Future<void> dvDbSeed(String root) async {
  Logger.log('Seeding database...');
  final seeds = discoverSeedFiles(root);
  if (seeds.isEmpty) {
    Logger.log(
      '❌ No seed files found. Add lib/database/seed.dart, lib/database/seeds.dart, lib/seeds/*.dart, or tool/seed.dart.',
      isError: true,
    );
    exitCode = 1;
    return;
  }
  for (final seed in seeds) {
    final relative = p.relative(seed.path, from: root);
    Logger.log('  [*] Running seed: $relative');
    final result = await Process.run(
      'dart',
      <String>['run', relative],
      workingDirectory: root,
      runInShell: true,
    );
    stdout.write(result.stdout);
    stderr.write(result.stderr);
    if (result.exitCode != 0) {
      Logger.log('❌ Seed failed: $relative', isError: true);
      exitCode = result.exitCode;
      return;
    }
  }
  Logger.log('Database seeded successfully from ${seeds.length} file(s).');
}

class DartvelDbSchema {
  const DartvelDbSchema({required this.tables});

  final List<DartvelDbTable> tables;

  Map<String, Object?> toJson() => <String, Object?>{
        'version': 1,
        'tables': tables.map((table) => table.toJson()).toList(growable: false),
      };
}

class DartvelDbTable {
  const DartvelDbTable({
    required this.name,
    required this.model,
    required this.source,
    this.module,
  });

  final String name;
  final String model;

  /// The model file, relative to the project that declares it.
  final String source;

  /// The module this table came from, or null for the application's own.
  ///
  /// Recorded so a snapshot says why the database has a table no model in
  /// this project declares.
  final String? module;

  Map<String, Object?> toJson() => <String, Object?>{
        'name': name,
        'model': model,
        'source': source,
        if (module != null) 'module': module,
      };
}

DartvelDbSchema discoverLocalSchema(String root) {
  final tables = <DartvelDbTable>[
    ..._tablesIn(root, module: null),
    for (final DVModuleMount mount in _modulesInThisDatabase(root))
      ..._tablesIn(
        p.join(root, mount.sourcePath),
        module: mount.id,
        // Schema-isolated means the parent's database and the module's own
        // tables within it, so the name carries the module id. This has to
        // be the same rule DVModule.table applies at run time: the day the
        // migration and the query disagree is the day the table is created
        // and never read.
        prefix: mount.data == 'schema-isolated' ? '${mount.id}_' : '',
      ),
  ];
  final claimed = <String, DartvelDbTable>{};
  for (final DartvelDbTable table in tables) {
    final DartvelDbTable? first = claimed[table.name];
    if (first == null) {
      claimed[table.name] = table;
      continue;
    }
    String owner(DartvelDbTable t) =>
        t.module == null ? 'the application' : 'module ${t.module}';
    // One database, one table of that name. Two models writing to it would
    // read each other's rows, and the columns of whichever lost would simply
    // not be there.
    throw StateError(
      'dartvel: ${owner(first)} and ${owner(table)} both declare the table '
      '${table.name}. Rename one of the models, or give the module a data '
      'mode of its own.',
    );
  }
  tables.sort((left, right) => left.name.compareTo(right.name));
  return DartvelDbSchema(tables: List<DartvelDbTable>.unmodifiable(tables));
}

/// The modules whose tables live in this application's database.
///
/// Only the ones compiled into it -- a federated or split-backend module runs
/// its own -- and only where the module's data mode puts its tables here.
/// Shared puts them here under the model's own name; schema-isolated puts
/// them here under the module's. A module with its own database or a remote
/// one keeps its tables there, and creating empty copies here would look
/// like its data had been lost.
List<DVModuleMount> _modulesInThisDatabase(String root) =>
    dvDiscoverModuleMounts(root)
        .where((DVModuleMount mount) =>
            mount.mounted &&
            (mount.data == 'shared' || mount.data == 'schema-isolated') &&
            (mount.deployment == DVModuleDeployment.embedded ||
                mount.deployment == DVModuleDeployment.backendOnly))
        .toList(growable: false);

List<DartvelDbTable> _tablesIn(
  String root, {
  required String? module,
  String prefix = '',
}) {
  final glob = Glob('lib/models/**.dart');
  const fs = LocalFileSystem();
  final tables = <DartvelDbTable>[];
  for (final entity in glob.listFileSystemSync(
    fs,
    root: root,
    followLinks: false,
  )) {
    if (entity.basename.endsWith('.dart') == false) continue;
    final sourceFile = File(entity.path);
    final content = dvDesugarPrimaryConstructors(sourceFile.readAsStringSync());
    final matches = RegExp(
      r'@DVModel\s*\([^)]*\)\s*(?:@pragma\([^)]*\)\s*)*class\s+([A-Za-z0-9_]+)',
      dotAll: true,
    ).allMatches(dvMaskAnnotationArgs(content, 'DVModel'));
    for (final match in matches) {
      final sourceClassName = match.group(1)!;
      if (!sourceClassName.startsWith('_')) {
        throw StateError(
          'Dartvel model generation inputs must be private. Rename '
          '$sourceClassName to _$sourceClassName before running db commands.',
        );
      }
      final model = sourceClassName.substring(1);
      tables.add(
        DartvelDbTable(
          name: '$prefix${model.toLowerCase()}s',
          model: model,
          source: p.relative(sourceFile.path, from: root).replaceAll(r'\', '/'),
          module: module,
        ),
      );
    }
  }
  return tables;
}

File localSchemaSnapshotFile(String root) =>
    File(p.join(root, '.dart_tool', 'dartvel_db', 'schema.snapshot.json'));

File remoteSchemaSnapshotFile(String root) => File(
      Platform.environment['DARTVEL_DB_REMOTE_SCHEMA'] ??
          p.join(root, '.dartvel', 'db', 'remote_schema.snapshot.json'),
    );

File pulledSchemaSnapshotFile(String root) =>
    File(p.join(root, '.dart_tool', 'dartvel_db', 'pulled_schema.snapshot.json'));

void writeLocalSchemaSnapshot(String root, DartvelDbSchema schema) {
  final output = localSchemaSnapshotFile(root);
  output.parent.createSync(recursive: true);
  const encoder = JsonEncoder.withIndent('  ');
  output.writeAsStringSync('${encoder.convert(schema.toJson())}\n');
}

List<File> discoverSeedFiles(String root) {
  final candidates = <File>[
    File(p.join(root, 'lib', 'database', 'seed.dart')),
    File(p.join(root, 'lib', 'database', 'seeds.dart')),
    File(p.join(root, 'tool', 'seed.dart')),
  ];
  final seedsDir = Directory(p.join(root, 'lib', 'seeds'));
  if (seedsDir.existsSync()) {
    candidates.addAll(
      seedsDir
          .listSync(followLinks: false)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart')),
    );
  }
  final found = candidates.where((file) => file.existsSync()).toList()
    ..sort((left, right) => left.path.compareTo(right.path));
  return List<File>.unmodifiable(found);
}

/// What a migration run actually did.
///
/// `dartvel db migrate` said it had migrated and had touched no database. It
/// discovered a list of table names, printed "[+] Migrated table: orders" for
/// each one and "Migration complete. N tables synced successfully", and wrote
/// a JSON snapshot. No statement was ever executed, and the generated
/// `createTableSql` -- one per model, correct, carrying the tenant column --
/// was called by nothing anywhere in the repository.
///
/// This is what it does now, and [skippedReason] is the honest half: the CLI
/// has no connection to a managed Postgres or MySQL, and saying so with the
/// statements written out is worth more than a green line.
class DVMigrationReport {
  const DVMigrationReport({
    required this.applied,
    this.added = const <String>[],
    this.needsTenant = const <String>[],
    this.indexes = const <String>[],
    this.failedIndexes = const <String>[],
    this.foreignKeys = const <String>[],
    this.foreignKeysNotAdded = const <String>[],
    this.failedForeignKeys = const <String>[],
    this.typeMismatches = const <String>[],
    this.upgraded = const <String>[],
    this.rekeyed = const <String>[],
    this.skippedReason,
    this.sqlFile,
  });

  /// Indexes made, foreign keys added, and what could not be, as
  /// [DVGeneratedSchemaReport] describes them.
  final List<String> indexes;
  final List<String> failedIndexes;
  final List<String> foreignKeys;
  final List<String> foreignKeysNotAdded;
  final List<String> failedForeignKeys;

  /// Number columns still stored as text, and those converted.
  final List<String> typeMismatches;
  final List<String> upgraded;

  /// Tenant-scoped tables rebuilt to be keyed by tenant and id.
  final List<String> rekeyed;

  /// Tables whose statement ran.
  final List<String> applied;

  /// Columns added to a table that was already there, as `table.column`.
  ///
  /// CREATE TABLE IF NOT EXISTS is a no-op against a table that exists, so a
  /// model that gained a column since the table was made never got it, and
  /// every query naming that column failed against a database the migration
  /// had just reported as migrated.
  final List<String> added;

  /// Tables whose rows would be hidden by adding the tenant column, and
  /// which were left alone until somebody says whose those rows are.
  ///
  /// Rows written before the column existed belong to no tenant, and a
  /// predicate on every read hides all of them from everybody. That is not a
  /// smaller version of the feature: the table reads as empty, which looks
  /// like data loss and cannot be told apart from it.
  final List<String> needsTenant;

  /// Why nothing ran, or null when something did.
  final String? skippedReason;

  /// Where the statements were written when they could not be run.
  final String? sqlFile;
}

/// The statements the generator wrote down, or an empty list.
///
/// Read rather than rebuilt. A second parser deciding what a table's columns
/// are is how a migration comes to create one shape while the queries read
/// another, with neither side noticing.
List<Map<String, Object?>> dvGeneratedSchema(String root) {
  final File file = File(p.join(root, '.dart_tool', 'dartvel_schema.g.json'));
  if (!file.existsSync()) return const <Map<String, Object?>>[];
  final Object? decoded = jsonDecode(file.readAsStringSync());
  if (decoded is! Map) return const <Map<String, Object?>>[];
  final Object? tables = decoded['tables'];
  if (tables is! List) return const <Map<String, Object?>>[];
  return tables.whereType<Map<String, Object?>>().toList(growable: false);
}

/// `dartvel.database` from pubspec.yaml: the provider and where it lives.
({String provider, String path}) dvDatabaseSettings(String root) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return (provider: 'sqlite', path: 'dartvel.db');
  // Deliberately not the YAML package's full loader: this is two scalars and
  // the command already reads the file for nothing else.
  final Object? loaded = loadYaml(pubspec.readAsStringSync());
  final Object? dartvel = loaded is Map ? loaded['dartvel'] : null;
  final Object? database = dartvel is Map ? dartvel['database'] : null;
  final Object? provider = database is Map ? database['provider'] : null;
  final Object? path = database is Map ? database['path'] : null;
  return (
    provider: (provider ?? 'sqlite').toString(),
    path: (path ?? 'dartvel.db').toString(),
  );
}

/// Runs the generated statements against the configured database.
///
/// SQLite is applied here because it is the one the framework can reach: the
/// specification makes local development zero-config with SQLite, and the
/// file is beside the project. Anything else is written out with the reason
/// it was not run, because the alternative is what this replaces -- a
/// success message for work that did not happen.
Future<DVMigrationReport> dvApplyMigrations(
  String root, {
  String? tenant,
  bool orphanExistingRows = false,
  bool upgradeColumnTypes = false,
  String? databaseUrl,
}) async {
  final List<Map<String, Object?>> tables = dvGeneratedSchema(root);
  if (tables.isEmpty) {
    return const DVMigrationReport(applied: <String>[]);
  }

  final ({String provider, String path}) settings = dvDatabaseSettings(root);
  // The engine the written-out statements are for: each one's own quotes
  // around every name, so a field called order is a column there too.
  final DVDatabaseEngine engine = switch (settings.provider) {
    'postgres' || 'postgresql' => DVDatabaseEngine.postgres,
    'mysql' || 'mariadb' => DVDatabaseEngine.mysql,
    _ => DVDatabaseEngine.sqlite,
  };
  final List<String> statements = <String>[
    for (final Map<String, Object?> table in tables)
      if (table['createSql'] is String)
        dvGeneratedSqlFor(table['createSql']! as String, engine),
    for (final Map<String, Object?> table in tables) ...<String>[
      for (final Object? index in (table['indexes'] as List<Object?>? ?? const <Object?>[]))
        if (index is Map)
          dvIndexSql(
            '${table['table']}',
            <String>[for (final Object? c in index['columns'] as List<Object?>) '$c'],
            unique: index['unique'] == true,
            engine: engine,
          ),
    ],
    // A table made before generated models carried a version is not changed
    // by CREATE TABLE IF NOT EXISTS, and the privacy walk refuses a table
    // without the column. PostgreSQL can add it without knowing whether it
    // is there; MySQL and SQLite have no IF NOT EXISTS for a column, so there
    // it waits for a migration that can see the table.
    if (settings.provider == 'postgres' || settings.provider == 'postgresql')
      for (final Map<String, Object?> table in tables)
        if (table['columnTypes'] is Map)
          for (final Object? column in (table['columnTypes']! as Map).keys)
            dvAddColumnSql(dvAddColumnFor(table, '$column'),
                ifNotExists: true, engine: engine),
  ];

  // PostgreSQL and MySQL are applied when a connection is given: DATABASE_URL
  // (or databaseUrl), the same one the application reads. Without one the
  // statements are written out, with the reason.
  final String? url = databaseUrl ?? Platform.environment['DATABASE_URL'];
  if (settings.provider != 'sqlite' && url != null && url.isNotEmpty) {
    final DVDatabaseConnection connection = DVDatabaseConnection.parse(url);
    final DVDatabaseAdapter remote = connection.open();
    try {
      final DVGeneratedSchemaReport report = await dvApplyGeneratedSchema(
        remote,
        tables,
        engine: connection.engine,
        tenant: tenant,
        orphanExistingRows: orphanExistingRows,
        upgradeColumnTypes: upgradeColumnTypes,
      );
      return _migrationReportOf(report);
    } finally {
      final Object adapter = remote;
      if (adapter is DVPostgresDatabaseAdapter) await adapter.close();
      if (adapter is DVMySqlDatabaseAdapter) await adapter.close();
    }
  }

  if (settings.provider != 'sqlite') {
    final File sql = File(
      p.join(root, '.dart_tool', 'dartvel_migration.sql'),
    );
    sql.parent.createSync(recursive: true);
    sql.writeAsStringSync('${statements.map((String s) => '$s;').join('\n')}\n');
    return DVMigrationReport(
      applied: const <String>[],
      skippedReason:
          'dartvel db migrate applies SQLite here and this project uses '
          '${settings.provider}. The CLI has no connection to it, so the '
          'statements are in ${p.relative(sql.path, from: root)} to run '
          'against your database.',
      sqlFile: sql.path,
    );
  }

  final String file = p.isAbsolute(settings.path)
      ? settings.path
      : p.join(root, settings.path);
  // The framework's own adapter, not a second sqlite3 dependency here. Two
  // ways to open the same file is how the migration comes to enable
  // foreign keys and the application not to.
  final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(file);
  final DVGeneratedSchemaReport report;
  try {
    // The same application a web-server binary makes when it starts.
    report = await dvApplyGeneratedSchema(
      db,
      tables,
      engine: DVDatabaseEngine.sqlite,
      tenant: tenant,
      orphanExistingRows: orphanExistingRows,
      upgradeColumnTypes: upgradeColumnTypes,
    );
  } finally {
    db.close();
  }
  return _migrationReportOf(report);
}

DVMigrationReport _migrationReportOf(DVGeneratedSchemaReport report) =>
    DVMigrationReport(
      applied: report.applied,
      added: report.added,
      needsTenant: report.needsTenant,
      indexes: report.indexes,
      failedIndexes: report.failedIndexes,
      foreignKeys: report.foreignKeys,
      foreignKeysNotAdded: report.foreignKeysNotAdded,
      failedForeignKeys: report.failedForeignKeys,
      typeMismatches: report.typeMismatches,
      upgraded: report.upgraded,
      rekeyed: report.rekeyed,
    );

/// The columns a SQLite table actually has.
///
/// The question a migration has to be able to ask: CREATE TABLE IF NOT EXISTS
/// is a no-op against a table that is already there, so a model that gained a
/// column since the table was made does not get it, and every query naming
/// that column fails against a database the migration just reported as
/// migrated.
Future<List<String>> dvSqliteColumns(String file, String table) async {
  if (!File(file).existsSync()) return const <String>[];
  final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(file);
  try {
    // The same read the migration makes when it decides what a table is
    // missing. Two ways to ask a table what its columns are is how one of
    // them comes to be right.
    return await _columns(db, table);
  } finally {
    db.close();
  }
}



Future<List<String>> _columns(SqliteDVDatabaseAdapter db, String table) async {
  final List<Map<String, Object?>> rows =
      await db.query('PRAGMA table_info($table)');
  return rows
      .map((Map<String, Object?> row) => '${row['name']}')
      .toList(growable: false);
}

/// Runs one statement against a SQLite file. For tests and for the seeder.
Future<void> dvSqliteExecute(String file, String sql) async {
  final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(file);
  try {
    await db.execute(sql);
  } finally {
    db.close();
  }
}

/// Where overrides of the production gate are written down, one JSON record a
/// line.
File dvSchemaOverrideLog(String root) =>
    File(p.join(root, '.dartvel', 'db', 'schema_overrides.jsonl'));

/// The changes `dartvel db migrate` would make, as schema changes.
///
/// Exactly what migrate applies and nothing more: a table that is missing is
/// created and a column that is missing is added as nullable TEXT. A column
/// the model no longer has is left alone, because migrate never drops one, so
/// the plan does not claim it would.
List<DVSchemaChange> dvPendingSchemaChanges(
  List<Map<String, Object?>> generated,
  Map<String, List<String>> existing,
) {
  final List<DVSchemaChange> changes = <DVSchemaChange>[];
  for (final Map<String, Object?> table in generated) {
    final String name = '${table['table']}';
    final List<String> want = <String>[
      for (final Object? column
          in (table['columns'] as List<Object?>? ?? const <Object?>[]))
        '$column',
    ];
    final List<String>? have = existing[name];
    if (have == null || have.isEmpty) {
      changes.add(DVCreateTable(name, want));
      continue;
    }
    for (final String column in want) {
      if (!have.contains(column)) changes.add(dvAddColumnFor(table, column));
    }
  }
  return changes;
}


/// Classifies the pending migration.
///
/// Against [against], a snapshot of production, the columns and row counts
/// are production's and the classification is that of production's server
/// and version. Otherwise the columns are the local SQLite database's and the
/// classification comes from the SQLite library this process links. A
/// provider the CLI cannot reach, with no snapshot, has nothing to classify
/// with, and every change is then blocking.
Future<DVSchemaPlan> dvPlanMigration(
  String root, {
  DVSchemaSnapshot? against,
}) async {
  final List<Map<String, Object?>> generated = dvGeneratedSchema(root);
  const DVSchemaPlanner planner = DVSchemaPlanner();
  if (against != null) {
    return planner.plan(
      dvPendingSchemaChanges(generated, <String, List<String>>{
        for (final MapEntry<String, DVSchemaSnapshotTable> table
            in against.tables.entries)
          table.key: table.value.columns,
      }),
      against.classifier,
      rows: against.rows,
    );
  }

  final ({String provider, String path}) settings = dvDatabaseSettings(root);
  if (settings.provider != 'sqlite') {
    return planner.plan(
      dvPendingSchemaChanges(generated, const <String, List<String>>{}),
      null,
    );
  }
  final String file = p.isAbsolute(settings.path)
      ? settings.path
      : p.join(root, settings.path);
  final Map<String, List<String>> existing = <String, List<String>>{
    for (final Map<String, Object?> table in generated)
      // dvSqliteColumns does not open a file that is not there: opening
      // creates it, and a plan must not create the database it plans for.
      '${table['table']}': await dvSqliteColumns(file, '${table['table']}'),
  };
  // The rules of the library this process links, which is the library that
  // will run the statements.
  final SqliteDVDatabaseAdapter linked = SqliteDVDatabaseAdapter.memory();
  final DVSchemaClassifier rules;
  try {
    rules = linked.schemaRules;
  } finally {
    linked.close();
  }
  return planner.plan(dvPendingSchemaChanges(generated, existing), rules);
}

/// Reads rows from a SQLite file.
Future<List<Map<String, Object?>>> dvSqliteRows(
  String file,
  String sql,
) async {
  final SqliteDVDatabaseAdapter db = SqliteDVDatabaseAdapter.file(file);
  try {
    return await db.query(sql);
  } finally {
    db.close();
  }
}
