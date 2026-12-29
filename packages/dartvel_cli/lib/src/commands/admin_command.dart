@DVCommand.group(name: 'admin', description: 'Say who may open Studio. (admin generate is deprecated.)')
library;

import 'dart:io';

import '../generators/annotation_args.dart';
import '../generators/primary_constructors.dart';
import '../utils/logger.dart';
import 'db_command.dart' show dvDatabaseSettings;
import 'dv_command_adapter.dart';
import 'package:dartvel_core/dartvel.dart'
    show
        DVCommand,
        DVDatabaseAdapter,
        DVDatabaseConnection,
        DVRecordAdapter,
        DVFilter,
        DVStudioClaim,
        DVStudioGrant,
        DVStudioGrants,
        DVTenants,
        SqliteDVDatabaseAdapter;
import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart' show loadYaml;

import '../build/admin_mount.dart' show dvAdminMount;

class AdminCommand extends Command<void> {
  @override
  final String name = 'admin';

  @override
  String get description =>
      'Say who may open Studio. (admin generate is deprecated.)';

  /// [root] is the project; null reads the working directory when the command
  /// runs. A test passes its own, because that directory is one value shared
  /// by every suite in the process. [environment], [out] and [setExitCode]
  /// are the process's own when null.
  AdminCommand({
    String? root,
    Map<String, String>? environment,
    void Function(String line)? out,
    void Function(int code)? setExitCode,
  }) {
    final DVAdminCommandIo io = DVAdminCommandIo(
      root: root,
      environment: environment ?? Platform.environment,
      out: out ?? Logger.log,
      setExitCode: setExitCode ?? ((int code) => exitCode = code),
    );
    addSubcommand(AdminGenerateCommand(root: root));
    for (final String command in <String>['admin grant', 'admin revoke', 'admin list', 'admin setup-code']) {
      addSubcommand(DVCommandAdapter(dvGeneratedCommand(command), presets: <String, Object>{'io': io}));
    }
  }
}

/// What `admin grant`, `revoke` and `list` read and write besides the
/// database. A test gives its own.
class DVAdminCommandIo {
  DVAdminCommandIo({
    required this._root,
    required this.environment,
    required this.out,
    required this.setExitCode,
  });

  /// The process's own: the working directory, environment, log and exit code.
  DVAdminCommandIo.standard()
      : _root = null,
        environment = Platform.environment,
        out = Logger.log,
        setExitCode = ((int code) => exitCode = code);

  final String? _root;
  final Map<String, String> environment;
  final void Function(String line) out;
  final void Function(int code) setExitCode;

  String get root => _root ?? Directory.current.path;

  void fail(String message) {
    out(message);
    setExitCode(1);
  }
}

/// What `grant`, `revoke` and `list` share: the database the grants live in.
///
/// Studio opens on a deployed application only for a person granted
/// `Studio.access`, and the running backend reads those grants from its own
/// database. So these write to that database and nowhere else: `--database`
/// names a SQLite file (a web-server binary keeps its own in
/// `dartvel_data/data.db` beside itself), else `DATABASE_URL`, else the
/// SQLite file `dartvel.database` names. A file that does not exist is
/// refused rather than created, because a grant written into a new empty
/// database is one no server reads, reported as done.
abstract class _AdminGrantsCommand {
  _AdminGrantsCommand(this.io, {required this.name, this.database, String? tenant})
      : tenant = tenant ?? DVTenants.defaultTenant;

  final DVAdminCommandIo io;

  /// The subcommand, as its messages name it.
  final String name;

  /// `--database`, when given.
  final String? database;

  /// `--tenant`; list shows every tenant's grants, so it takes none.
  final String tenant;

  DVDatabaseAdapter? openDatabase() {
    final String? declared = database;
    if (declared != null && declared.trim().isNotEmpty) {
      final String file =
          p.isAbsolute(declared) ? declared : p.join(io.root, declared);
      if (!File(file).existsSync()) {
        io.fail('No database exists at $file. Point --database at the SQLite '
            'file the application runs with.');
        return null;
      }
      return SqliteDVDatabaseAdapter.file(file);
    }
    final DVDatabaseConnection? connection;
    try {
      connection = DVDatabaseConnection.fromEnvironment(io.environment);
    } on Object catch (error) {
      io.fail('DATABASE_URL cannot be read: $error');
      return null;
    }
    if (connection != null) return connection.open();
    final ({String provider, String path}) settings =
        dvDatabaseSettings(io.root);
    if (settings.provider != 'sqlite') {
      io.fail('dartvel.database uses ${settings.provider}, and DATABASE_URL is '
          'not set, so there is no connection to it. Set DATABASE_URL.');
      return null;
    }
    final String file = p.isAbsolute(settings.path)
        ? settings.path
        : p.join(io.root, settings.path);
    if (!File(file).existsSync()) {
      io.fail('No database exists at $file. Set --database or DATABASE_URL '
          'to the database the application runs with.');
      return null;
    }
    return SqliteDVDatabaseAdapter.file(file);
  }

  /// The one account the command names, or null having said why.
  Future<String?> account(List<String> rest) async {
    if (rest.length != 1 || rest.single.trim().isEmpty) {
      io.fail('Name one account: dartvel admin $name <user-id>. The id is the '
          'one the application signs the person in as.');
      return null;
    }
    final String input = rest.single.trim();
    // If input looks like an email, resolve it to an account ID.
    if (input.contains('@')) {
      final DVDatabaseAdapter? database = openDatabase();
      if (database == null) return null;
      final DVRecordAdapter accounts = DVRecordAdapter.over(database);
      final List<Map<String, Object?>> rows = await accounts.find(
        'dv_accounts',
        fields: const <String>['id'],
        where: DVFilter.equals('email', input),
        limit: 1,
      );
      if (rows.isEmpty) {
        io.fail('No account found with email $input.');
        return null;
      }
      return '${rows.first['id']}';
    }
    return input;
  }
}

// The tenant default is DVTenants.defaultTenant, written as the literal so
// help shows it as it did.
@DVCommand(
  name: 'admin grant',
  description: 'Let an account open Studio (Studio.access) on a deployed application.',
  invocation: 'dartvel admin grant [arguments]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _adminGrant(
  List<String> account, {
  @DVCommand.option(
    help: 'The SQLite file the application uses, such as '
        'dartvel_data/data.db beside a web-server binary. Defaults to '
        'DATABASE_URL, then dartvel.database.',
  )
  String? database,
  @DVCommand.option(help: 'The tenant the account signs in on.') String tenant = 'default',
  @DVCommand.option(fromHost: true) DVAdminCommandIo? io,
}) =>
    DartvelAdminGrant(io ?? DVAdminCommandIo.standard(), database: database, tenant: tenant).run(account);

@DVCommand(
  name: 'admin revoke',
  description: 'Take an account\'s Studio access away.',
  invocation: 'dartvel admin revoke [arguments]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _adminRevoke(
  List<String> account, {
  @DVCommand.option(
    help: 'The SQLite file the application uses, such as '
        'dartvel_data/data.db beside a web-server binary. Defaults to '
        'DATABASE_URL, then dartvel.database.',
  )
  String? database,
  @DVCommand.option(help: 'The tenant the account signs in on.') String tenant = 'default',
  @DVCommand.option(fromHost: true) DVAdminCommandIo? io,
}) =>
    DartvelAdminRevoke(io ?? DVAdminCommandIo.standard(), database: database, tenant: tenant).run(account);

@DVCommand(name: 'admin list', description: 'List the accounts that may open Studio.')
// ignore: unused_element -- read by the generator, never called here.
Future<void> _adminList({
  @DVCommand.option(
    help: 'The SQLite file the application uses, such as '
        'dartvel_data/data.db beside a web-server binary. Defaults to '
        'DATABASE_URL, then dartvel.database.',
  )
  String? database,
  @DVCommand.option(fromHost: true) DVAdminCommandIo? io,
}) =>
    DartvelAdminList(io ?? DVAdminCommandIo.standard(), database: database).run();

/// `dartvel admin grant <user-id>`.
class DartvelAdminGrant extends _AdminGrantsCommand {
  DartvelAdminGrant(super.io, {super.database, super.tenant}) : super(name: 'grant');

  Future<void> run(List<String> rest) async {
    final String? user = await account(rest);
    if (user == null) return;
    final DVDatabaseAdapter? database = openDatabase();
    if (database == null) return;
    await DVStudioGrants(database).grant(user, tenant: tenant);
    io.out('$user may open Studio on tenant $tenant.');
  }
}

/// `dartvel admin revoke <user-id>`.
class DartvelAdminRevoke extends _AdminGrantsCommand {
  DartvelAdminRevoke(super.io, {super.database, super.tenant}) : super(name: 'revoke');

  Future<void> run(List<String> rest) async {
    final String? user = await account(rest);
    if (user == null) return;
    final DVDatabaseAdapter? database = openDatabase();
    if (database == null) return;
    if (!await DVStudioGrants(database).revoke(user, tenant: tenant)) {
      io.fail('$user holds no Studio grant on tenant $tenant, so nothing was '
          'revoked.');
      return;
    }
    io.out('$user may no longer open Studio on tenant $tenant.');
  }
}

/// `dartvel admin list`.
class DartvelAdminList extends _AdminGrantsCommand {
  DartvelAdminList(super.io, {super.database}) : super(name: 'list');

  Future<void> run() async {
    final DVDatabaseAdapter? database = openDatabase();
    if (database == null) return;
    final List<DVStudioGrant> grants = await DVStudioGrants(database).list();
    if (grants.isEmpty) {
      io.out('Nobody may open Studio. Grant an account with '
          'dartvel admin grant <user-id>.');
      return;
    }
    for (final DVStudioGrant grant in grants) {
      io.out('${grant.userId}  tenant ${grant.tenant}  granted '
          '${grant.grantedAt.toIso8601String()}');
    }
  }
}

/// What `dartvel admin generate` and `dartvel devtools` say every time they
/// run, until they are removed.
///
/// Each page they write is a second copy of a Studio screen, without its URL
/// under the Studio grant, its server-rendered document or its theme; the
/// notice names the screen each one became.
const String dvAdminGenerateDeprecation =
    'dartvel admin generate and dartvel devtools are deprecated and will be '
    'removed after 3.53.\n'
    'Studio is the one admin. Open these screens instead, each behind the '
    'Studio grant:\n'
    '  models     -> /__studio/models (Model.query.Table() for a screen of your own)\n'
    '  queues     -> /__studio/queues\n'
    '  cache      -> /__studio/cache\n'
    '  routes     -> /__studio/routes\n'
    '  outbox     -> /__studio/outbox\n'
    '  policies   -> /__studio/policies\n'
    '  telemetry  -> /__studio/entitlements\n'
    'The files already written keep working until then.';

@DVCommand(name: 'admin generate', description: 'Deprecated, removed after 3.53: Studio is the admin. Writes the old admin pages.')
// ignore: unused_element -- read by the generator, never called here.
void _adminGenerate({
  @DVCommand.option(abbr: 'f', help: 'Overwrite generated admin files.') bool force = false,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    dvAdminGenerate(root ?? Directory.current.path, force: force);

/// `dartvel admin generate`.
void dvAdminGenerate(String root, {bool force = false}) {
  stdout.writeln(dvAdminGenerateDeprecation);
  final result = DartvelAdminGenerator.generate(root: Directory(root), force: force);
  for (final file in result.writtenFiles) {
    stdout.writeln('generated ${p.relative(file.path, from: root)}');
  }
  if (result.skippedFiles.isNotEmpty) {
    for (final file in result.skippedFiles) {
      stdout.writeln('exists ${p.relative(file.path, from: root)}');
    }
  }
}

/// `dartvel admin generate`, registered from the generated table.
class AdminGenerateCommand extends DVCommandAdapter {
  AdminGenerateCommand({String? root})
      : super(dvGeneratedCommand('admin generate'), presets: <String, Object>{if (root != null) 'root': root});
}

@DVCommand(description: 'Deprecated, removed after 3.53: Studio is the admin. Writes the old admin pages.')
// ignore: unused_element -- read by the generator, never called here.
void _devtools({
  @DVCommand.option(abbr: 'f', help: 'Overwrite generated devtools files.') bool force = false,
  @DVCommand.option(fromHost: true) String? root,
}) =>
    dvDevtools(root ?? Directory.current.path, force: force);

/// `dartvel devtools`.
void dvDevtools(String root, {bool force = false}) {
  stdout.writeln(dvAdminGenerateDeprecation);
  final result = DartvelAdminGenerator.generate(root: Directory(root), force: force);
  stdout.writeln('Dartvel devtools generated at /_dartvel_admin');
  stdout.writeln('Run dartvel dev and open /_dartvel_admin in the app.');
  stdout.writeln('files=${result.writtenFiles.length}, skipped=${result.skippedFiles.length}');
}

/// `dartvel devtools`, registered from the generated table.
class DevtoolsCommand extends DVCommandAdapter {
  DevtoolsCommand({String? root})
      : super(dvGeneratedCommand('devtools'), presets: <String, Object>{if (root != null) 'root': root});
}

class DartvelAdminGenerationResult {
  final List<File> writtenFiles;
  final List<File> skippedFiles;

  const DartvelAdminGenerationResult({
    required this.writtenFiles,
    required this.skippedFiles,
  });
}

class DartvelAdminGenerator {
  const DartvelAdminGenerator._();

  static DartvelAdminGenerationResult generate({
    required Directory root,
    required bool force,
  }) {
    final adminDir =
        Directory(p.join(root.path, 'lib', 'pages', '_dartvel_admin'))
          ..createSync(recursive: true);
    final files = <String, String>{
      'index.page.dart': _indexPage,
      'queues.page.dart': _queuesPage,
      'cache.page.dart': _cachePage,
      'routes.page.dart': _routesPage,
      'studio.page.dart': _studioPage,
      'models.page.dart': _modelsPage(_discoverModels(root)),
      'outbox.page.dart': _outboxPage,
      'policies.page.dart': _policiesPage,
      'telemetry.page.dart': _telemetryPage,
    };
    final written = <File>[];
    final skipped = <File>[];
    for (final entry in files.entries) {
      final file = File(p.join(adminDir.path, entry.key));
      if (file.existsSync() && !force) {
        skipped.add(file);
        continue;
      }
      file.writeAsStringSync(entry.value);
      written.add(file);
    }
    return DartvelAdminGenerationResult(
      writtenFiles: List<File>.unmodifiable(written),
      skippedFiles: List<File>.unmodifiable(skipped),
    );
  }

  /// The models an application declared, read the same way the model
  /// generator reads them.
  ///
  /// Scanned rather than configured: an admin that had to be told which
  /// models exist would silently omit every model added afterwards.
  static List<String> _discoverModels(Directory root) {
    final modelsDir = Directory(p.join(root.path, 'lib', 'models'));
    if (!modelsDir.existsSync()) return const <String>[];
    final pattern = RegExp(
      r'@DVModel\s*\([^)]*\)\s*(?:@pragma\([^)]*\)\s*)*class\s+_([A-Za-z0-9_]+)\b',
      dotAll: true,
    );
    final names = <String>{};
    for (final entity in modelsDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
    // Blanked annotation arguments, because `[^)]*` stops at the first
    // close parenthesis and a string argument can contain one. The model
    // generator masks the same way, and a model this misses while the
    // generator finds it is a table in the database with no row here.
      for (final match in pattern.allMatches(
        dvMaskAnnotationArgs(dvDesugarPrimaryConstructors(entity.readAsStringSync()), 'DVModel'),
      )) {
        names.add(match.group(1)!);
      }
    }
    return names.toList(growable: false)..sort();
  }

  /// The model CRUD page, one section per declared model.
  static String _modelsPage(List<String> models) {
    final buffer = StringBuffer()
      ..writeln("import '../../dartvel_client/dartvel_client.dart';")
      ..writeln("import 'package:flutter/widgets.dart';")
      ..writeln()
      ..writeln("@DVPage(title: 'Dartvel Models', path: '/_dartvel_admin/models', policy: DVPolicies.viewAdmin)")
      ..writeln("@pragma('vm:entry-point')")
      ..writeln('Widget _dartvelAdminModelsPage(BuildContext context) => '
          'buildDartvelAdminModelsPage(context);')
      ..writeln()
      ..writeln('Widget buildDartvelAdminModelsPage(BuildContext context) => '
          'DVBox.list([');
    buffer.writeln("    const DVText('Models').modifier(");
    buffer.writeln('      const DVModifier().fontSize(24)'
        '.fontWeight(FontWeight.bold),');
    buffer.writeln('    ),');
    if (models.isEmpty) {
      // An app with no models is a real state, and an empty page with no
      // explanation reads as a broken one.
      buffer.writeln("    const DVText('No @DVModel classes found in "
          "lib/models.'),");
    }
    for (final model in models) {
      buffer.writeln('    $model.Admin(),');
    }
    buffer.writeln('  ]).modifier(const DVModifier().padding(24));');
    return buffer.toString();
  }

  static const String _indexPage = '''
import '../../dartvel_client/dartvel_client.dart';
import 'package:flutter/widgets.dart';

@DVPage(title: 'Dartvel Admin', path: '/_dartvel_admin', policy: DVPolicies.viewAdmin)
@pragma('vm:entry-point')
Widget _dartvelAdminIndexPage(BuildContext context) => buildDartvelAdminIndexPage(context);

Widget buildDartvelAdminIndexPage(BuildContext context) => DVBox.list([
    const DVText('Dartvel Admin').modifier(
      const DVModifier().fontSize(28).fontWeight(.bold),
    ),
    DVText('Generated model, route, queue, cache, policy, and notification tools.'),
    DVBox.grid([
      dartvelAdminCard(context, 'Studio', '/_dartvel_admin/studio'),
      dartvelAdminCard(context, 'Models', '/_dartvel_admin/models'),
      dartvelAdminCard(context, 'Queues and Jobs', '/_dartvel_admin/queues'),
      dartvelAdminCard(context, 'Cache Tags', '/_dartvel_admin/cache'),
      dartvelAdminCard(context, 'Routes and Pages', '/_dartvel_admin/routes'),
      dartvelAdminCard(context, 'Outbox', '/_dartvel_admin/outbox'),
      dartvelAdminCard(context, 'Policies and Sync', '/_dartvel_admin/policies'),
      dartvelAdminCard(context, 'Entitlements and Events', '/_dartvel_admin/telemetry'),
    ], columns: 2),
  ]).modifier(const DVModifier().padding(24));

/// A card that opens the surface it names. Cards that named a page without
/// going to it left the admin unnavigable.
Widget dartvelAdminCard(BuildContext context, String label, String path) =>
    DVBox(DVText(label)).modifier(
      const DVModifier().card().padding(16).semanticButton().onTap(
        () => context.navigateToPage(DVRouteTarget(path)),
      ),
    );
''';

  static const String _outboxPage = '''
import '../../dartvel_client/dartvel_client.dart';
import 'package:flutter/widgets.dart';

@DVPage(title: 'Dartvel Outbox', path: '/_dartvel_admin/outbox', policy: DVPolicies.viewAdmin)
@pragma('vm:entry-point')
Widget _dartvelAdminOutboxPage(BuildContext context) => buildDartvelAdminOutboxPage(context);

/// Only an in-memory provider keeps a record a local admin can read; a remote
/// provider sends from its own infrastructure. Point these at the providers
/// the application configured.
DVMemoryMailProvider? dartvelAdminMailOutbox;
DVMemoryNotificationProvider? dartvelAdminNotificationOutbox;

Widget buildDartvelAdminOutboxPage(BuildContext context) => DVBox(
      DVOutboxAdmin(
        mail: dartvelAdminMailOutbox,
        notifications: dartvelAdminNotificationOutbox,
      ),
    ).modifier(const DVModifier().padding(24));
''';

  static const String _policiesPage = '''
import '../../dartvel_client/dartvel_client.dart';
import 'package:flutter/widgets.dart';

@DVPage(title: 'Dartvel Policies', path: '/_dartvel_admin/policies', policy: DVPolicies.viewAdmin)
@pragma('vm:entry-point')
Widget _dartvelAdminPoliciesPage(BuildContext context) => buildDartvelAdminPoliciesPage(context);

Widget buildDartvelAdminPoliciesPage(BuildContext context) =>
    const DVBox(DVPolicyAdmin()).modifier(const DVModifier().padding(24));
''';

  static const String _telemetryPage = '''
import '../../dartvel_client/dartvel_client.dart';
import 'package:flutter/widgets.dart';

@DVPage(title: 'Dartvel Telemetry', path: '/_dartvel_admin/telemetry', policy: DVPolicies.viewAdmin)
@pragma('vm:entry-point')
Widget _dartvelAdminTelemetryPage(BuildContext context) => buildDartvelAdminTelemetryPage(context);

/// Only local providers keep records this admin can read; a hosted billing or
/// analytics provider keeps them on its own infrastructure. Point these at
/// the providers the application configured.
DVLocalBillingProvider? dartvelAdminBilling;
LocalAnalyticsProvider? dartvelAdminAnalytics;

Widget buildDartvelAdminTelemetryPage(BuildContext context) => DVBox(
      DVTelemetryAdmin(
        billing: dartvelAdminBilling,
        analytics: dartvelAdminAnalytics,
      ),
    ).modifier(const DVModifier().padding(24));
''';

  static const String _studioPage = '''
import '../../dartvel_client/dartvel_client.dart';
import '../../dartvel_client/model_pages.g.dart' show dartvelStudioModels;
import 'package:flutter/widgets.dart';

@DVPage(title: 'Dartvel Studio', path: '/_dartvel_admin/studio', policy: DVPolicies.viewAdmin)
@pragma('vm:entry-point')
Widget _dartvelAdminStudioPage(BuildContext context) => buildDartvelAdminStudioPage(context);

/// Studio itself, over this application's own routes and data models: the
/// generated route manifest lists every page, the generated specs every
/// model, and a compiled page is previewed as its route builds it. What the
/// generator writes is one call to a tested widget in dartvel_flutter, so
/// it cannot drift from the Studio it opens.
Widget buildDartvelAdminStudioPage(BuildContext context) => const DVStudioInApp(
      routes: dartvelRouteManifest,
      models: dartvelStudioModels,
      preview: dartvelPagePreview,
    );
''';

  static const String _queuesPage = '''
import '../../dartvel_client/dartvel_client.dart';
import 'package:flutter/widgets.dart';

@DVPage(title: 'Dartvel Queues', path: '/_dartvel_admin/queues', policy: DVPolicies.viewAdmin)
@pragma('vm:entry-point')
Widget _dartvelAdminQueuesPage(BuildContext context) => buildDartvelAdminQueuesPage(context);

/// Jobs are stored per queue and nothing enumerates the names, so an
/// application lists the queues it dispatches to here.
const List<String> dartvelAdminQueues = <String>['default'];

Widget buildDartvelAdminQueuesPage(BuildContext context) =>
    const DVBox(DVQueueAdmin(queues: dartvelAdminQueues))
        .modifier(const DVModifier().padding(24));
'''; 

  static const String _cachePage = '''
import '../../dartvel_client/dartvel_client.dart';
import 'package:flutter/widgets.dart';

@DVPage(title: 'Dartvel Cache', path: '/_dartvel_admin/cache', policy: DVPolicies.viewAdmin)
@pragma('vm:entry-point')
Widget _dartvelAdminCachePage(BuildContext context) => buildDartvelAdminCachePage(context);

Widget buildDartvelAdminCachePage(BuildContext context) =>
    const DVBox(DVCacheAdmin()).modifier(const DVModifier().padding(24));
''';

  static const String _routesPage = '''
import '../../dartvel_client/dartvel_client.dart';
import 'package:flutter/widgets.dart';

@DVPage(title: 'Dartvel Routes', path: '/_dartvel_admin/routes', policy: DVPolicies.viewAdmin)
@pragma('vm:entry-point')
Widget _dartvelAdminRoutesPage(BuildContext context) => buildDartvelAdminRoutesPage(context);

/// Reads the generated manifest rather than a hand-kept list, so a page added
/// later shows up here without anyone remembering to register it.
Widget buildDartvelAdminRoutesPage(BuildContext context) =>
    const DVBox(DVRouteAdmin(routes: dartvelRouteManifest))
        .modifier(const DVModifier().padding(24));
''';
}

/// The pages `dartvel admin` writes, by the file each is written to.
///
/// Exposed so that what the scaffold generates can be asserted rather than
/// described. The eight of these shipped with no guard, no policy and no
/// role between them and anybody who could load the application -- and one
/// of them is the page builder, whose documents the router prefers over the
/// pages the application shipped with.
Map<String, String> dvAdminScaffoldPages() => <String, String>{
      'index.page.dart': DartvelAdminGenerator._indexPage,
      'queues.page.dart': DartvelAdminGenerator._queuesPage,
      'cache.page.dart': DartvelAdminGenerator._cachePage,
      'routes.page.dart': DartvelAdminGenerator._routesPage,
      'studio.page.dart': DartvelAdminGenerator._studioPage,
      'models.page.dart': DartvelAdminGenerator._modelsPage(const <String>[]),
      'outbox.page.dart': DartvelAdminGenerator._outboxPage,
      'policies.page.dart': DartvelAdminGenerator._policiesPage,
      'telemetry.page.dart': DartvelAdminGenerator._telemetryPage,
    };

@DVCommand(
  name: 'admin setup-code',
  description: 'Print a fresh one-time code to claim Studio at <mount>/setup, when nobody owns it yet.',
  invocation: 'dartvel admin setup-code [arguments]',
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _adminSetupCode({
  @DVCommand.option(
    help: 'The SQLite file the application uses, such as '
        'dartvel_data/data.db beside a web-server binary. Defaults to '
        'DATABASE_URL, then dartvel.database.',
  )
  String? database,
  @DVCommand.option(fromHost: true) DVAdminCommandIo? io,
}) =>
    DartvelAdminSetupCode(io ?? DVAdminCommandIo.standard(), database: database).run();

/// `dartvel admin setup-code`: a new setup code, for an operator who lost the
/// log line the server printed on its first start. Replaces any waiting code;
/// refused once anybody holds a Studio grant.
class DartvelAdminSetupCode extends _AdminGrantsCommand {
  DartvelAdminSetupCode(super.io, {super.database}) : super(name: 'setup-code');

  Future<void> run() async {
    final DVDatabaseAdapter? database = openDatabase();
    if (database == null) return;
    final DVStudioClaim claim = DVStudioClaim(database);
    if (await claim.hasOwner()) {
      io.fail('Studio already has an owner, so no setup code is issued. Let '
          'more people in with dartvel admin grant <user-id>.');
      return;
    }
    await claim.issue(mount: _mount(), announce: io.out);
  }

  /// The project's Studio mount, as `dartvel.admin.path` sets it.
  String _mount() {
    final File pubspec = File(p.join(io.root, 'pubspec.yaml'));
    Object? dartvel;
    try {
      if (pubspec.existsSync()) {
        final Object? yaml = loadYaml(pubspec.readAsStringSync());
        dartvel = yaml is Map ? yaml['dartvel'] : null;
      }
    } on Object {
      dartvel = null;
    }
    return dvAdminMount(dartvel, release: true).path;
  }
}
