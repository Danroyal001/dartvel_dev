import 'package:path/path.dart' as p;
import '../graph/project_graph.dart';
import '../deploy/function_deploy.dart';
import '../secrets/secrets_analysis.dart';
import 'dart:io';
import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:dartvel_core/dartvel.dart' show DVHttpSend;
import '../cloud/cloud_build.dart';
import '../deploy/store_deploy.dart';
import '../deploy/store_plan.dart';
import '../utils/logger.dart';
import '../preview/preview_cli.dart';
import '../build/build_changes.dart';
import '../deploy/deploy_watch.dart';
import '../deploy/server_deploy.dart';
import '../build/server_binary.dart' show dvServerBinaryPath;
import '../utils/build_runner.dart' show readPubspecYaml;

typedef DeployProcessRun = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  bool runInShell,
});

/// Runs `dartvel build` with [arguments] in the project, its output on the
/// console; the exit code.
typedef DVDeployBuildRun = Future<int> Function(List<String> arguments);

/// Deploys a built binary to a server target.
typedef DVServerDeploy = Future<DVServerDeployResult> Function(
    DVServerDeployTarget target, File binary, DVBuildChangesReport? changes);

/// Switches a server target back to an earlier release.
typedef DVServerRollbackRun = Future<DVServerDeployResult> Function(DVServerDeployTarget target, String? to);

class DeployCommand extends Command<void> {
  /// [root] and [cloud] are for the store form; null reads the working
  /// directory and reaches the real Dartvel Cloud.
  DeployCommand({
    DeployProcessRun? processRun,
    String? root,
    DVCloudBuilder? cloud,
    DVPreviewHostResolver? previewHost,
    DVPreviewGit? git,
    DateTime Function()? clock,
    void Function(String line)? out,
    Map<String, String>? environment,
    DVHttpSend? storeHttp,
    DVDeployBuildRun? buildRun,
    DVServerDeploy? serverDeploy,
    DVServerRollbackRun? serverRollback,
  })  : _root = root,
        _serverRollback = serverRollback,
        _buildRun = buildRun,
        _serverDeploy = serverDeploy,
        _previewHost = previewHost ?? dvNoPreviewHost,
        _git = git ?? dvRunGit,
        _clock = clock ?? DateTime.now,
        _out = out ?? print,
        _environment = environment ?? Platform.environment,
        _processRun = processRun ?? Process.run,
        _store = DVStoreDeploy(
          // The upload runs in the project, which is the working directory
          // this command already runs everything else in.
          processRun: processRun == null
              ? null
              : (String executable, List<String> arguments,
                      {String? workingDirectory, bool runInShell = false}) =>
                  processRun(executable, arguments, runInShell: runInShell),
          root: root,
          cloud: cloud,
          http: storeHttp,
        ) {
    argParser
      ..addFlag('preview', negatable: false, help: 'Create or redeploy an isolated branch deployment')
      ..addFlag('list', negatable: false, help: 'With --preview: list branch deployments')
      ..addFlag('open', negatable: false, help: 'With --preview: print the branch deployment URL')
      ..addFlag('logs', negatable: false, help: 'With --preview: request logs (not yet supported by adapters)')
      ..addFlag('follow', negatable: false, help: 'With --preview --logs: follow logs (not yet supported)')
      ..addFlag('destroy', negatable: false, help: 'With --preview: destroy the branch deployment and its resources')
      ..addFlag('sweep', negatable: false, help: 'With --preview: destroy expired deployments and suspend idle ones')
      ..addOption('branch', help: 'With --preview: branch name (defaults to CI head, then checkout)')
      ..addOption('from-pr', help: 'With --preview: pull request number for creation')
      ..addMultiOption('closed-pr', help: 'With --preview --sweep: closed pull request numbers')
      ..addOption('target',
          abbr: 't',
          allowed: ['web', 'server', 'all'],
          defaultsTo: 'all',
          help: 'Deployment target')
      ..addOption('provider',
          // Checked in run() rather than by `allowed`, so a bare firebase is
          // answered with the two things it could mean instead of the
          // parser's "not an allowed value".
          help: 'Where the web build or the server is hosted: '
              'server (the web-server binary installed under '
              'dartvel.deploy.server, on this machine or over ssh), '
              'firebase-hosting (Firebase Hosting, with the firebase CLI), '
              'vercel, netlify, cloudflare (Cloudflare Pages, with wrangler), '
              'or custom to build only and deploy from build/ yourself.')
      ..addOption('environment',
          abbr: 'e',
          defaultsTo: 'production',
          help: 'Environment to deploy to. Declared secrets required for it '
              'must resolve before anything ships.')
      ..addFlag('functions',
          negatable: false,
          help: 'Function mode: write a deployment artifact per backend '
              'function instead of deploying the whole build.')
      ..addOption('function-target',
          help: 'Where the functions go: '
              '${dvFunctionDeployTargets.join(', ')}.',
          defaultsTo: 'container')
      ..addFlag('dev',
          negatable: false,
          help: 'A development deploy: a fast web-server build (the JavaScript '
              'app alone, no WebAssembly, no page capture) installed on '
              'the development server, dartvel.deploy.dev (by default this '
              'machine, .dartvel/dev-deploy, port 8088).')
      ..addFlag('watch',
          negatable: false,
          help: 'With --dev or --provider server: build and deploy again '
              'after every edit. Each build reruns only the steps whose '
              'inputs changed, and an unchanged binary is not redeployed.')
      ..addFlag('rollback',
          negatable: false,
          help: 'With --provider server: switch back to the release that served '
              'before the current one (or --to), restart it and check it answers. '
              'Builds nothing.')
      ..addOption('to',
          help: 'With --rollback: the release to go back to, by its directory '
              'name under releases/.')
      ..addFlag('build', defaultsTo: true, help: 'Build before deploying')
      ..addFlag('verify', defaultsTo: true, help: 'Verify deployment')
      ..addOption('store',
          allowed: dvStores,
          allowedHelp: {
            'play': 'Google Play, through its API, to the track '
                'dartvel.deploy.stores.play names, with the text in store/.',
            'appstore': 'App Store Connect.',
            'testflight': 'TestFlight.',
            'firebase-app-distribution':
                'Firebase App Distribution, to its tester groups.',
          },
          help: 'Deploy a built application to a store or a tester group '
              'instead of a web build or a server. Declared under '
              'dartvel.deploy.stores in pubspec.yaml; build it first with '
              'dartvel build. Takes none of --target, --provider, --functions '
              'or --function-target.')
      ..addFlag('dry-run',
          defaultsTo: false,
          negatable: false,
          help: 'With --store: print the upload that would run, and run '
              'nothing.')
      ..addOption('artifact',
          help: 'With --store: the file to upload, when it is not where the '
              'build puts it.')
      ..addFlag('cloud',
          defaultsTo: false,
          negatable: false,
          help: 'With --store: build and deploy on Dartvel Cloud, with the '
              'credentials kept there by dartvel key cloud. With --dry-run '
              'the worker prints the upload instead of making it. Play gets '
              'an App Bundle and App Store Connect a signed IPA, both built '
              'in release. Needs a paid Dartvel Cloud plan.')
      ..addOption('cloud-token',
          help: 'The Dartvel Cloud token for --cloud. Defaults to '
              'DARTVEL_CLOUD_TOKEN, which keeps it out of shell history.');
  }

  final String? _root;
  final DVPreviewHostResolver _previewHost;
  final DVPreviewGit _git;
  final DateTime Function() _clock;
  final void Function(String line) _out;
  final Map<String, String> _environment;

  static const _branchActions = ['list', 'open', 'logs', 'destroy', 'sweep'];
  static const _branchOptions = [..._branchActions, 'branch', 'from-pr', 'closed-pr', 'follow'];

  final DeployProcessRun _processRun;
  final DVStoreDeploy _store;
  final DVDeployBuildRun? _buildRun;
  final DVServerDeploy? _serverDeploy;
  final DVServerRollbackRun? _serverRollback;

  /// The options that only mean something with --store, and the ones that
  /// mean something only without it.
  static const List<String> _providers = <String>[
    'server',
    'firebase-hosting',
    'vercel',
    'netlify',
    'cloudflare',
    'custom',
  ];

  static const List<String> _storeOnly = <String>[
    'dry-run',
    'artifact',
    'cloud',
    'cloud-token',
  ];
  static const List<String> _hostOnly = <String>[
    'target',
    'provider',
    'functions',
    'function-target',
  ];

  @override
  final String name = 'deploy';

  @override
  String get description =>
      'Deploy to production: a web build or a server (--provider), or an '
      'application to a store (--store), or an isolated branch (--preview).';

  @override
  Future<void> run() async {
    final ArgResults args = argResults!;
    if (args['preview'] == true) {
      final incompatible = [
        for (final option in [..._storeOnly, ..._hostOnly, 'store', 'environment', 'build', 'verify', 'dev', 'watch', 'rollback', 'to'])
          if (args.wasParsed(option)) '--$option',
      ];
      if (incompatible.isNotEmpty) usageException('--preview cannot be combined with ${incompatible.join(', ')}.');
      if (args.rest.isNotEmpty) usageException('--preview takes flags, not positional arguments.');
      final actions = [for (final action in _branchActions) if (args[action] == true) action];
      if (actions.length > 1) usageException('Choose only one branch deployment action.');
      final action = actions.isEmpty ? 'create' : actions.single;
      final allowed = switch (action) {
        'create' => ['branch', 'from-pr'],
        'open' || 'destroy' => ['branch'],
        'logs' => ['branch', 'follow'],
        'sweep' => ['closed-pr'],
        _ => <String>[],
      };
      for (final option in ['branch', 'from-pr', 'closed-pr', 'follow']) {
        if (args.wasParsed(option) && !allowed.contains(option)) {
          usageException('--$option is not valid for $action.');
        }
      }
      exitCode = await dvRunPreviewLifecycle([
        action,
        for (final option in ['branch', 'from-pr'])
          if (args.wasParsed(option)) ...['--$option', args[option] as String],
        for (final value in args['closed-pr'] as List<String>) ...['--closed-pr', value],
        if (args['follow'] == true) '--follow',
      ], root: _root ?? Directory.current.path, host: _previewHost, git: _git,
          clock: _clock, out: _out, environment: _environment);
      return;
    }
    for (final option in _branchOptions) {
      if (args.wasParsed(option)) usageException('--$option requires --preview.');
    }
    final bool dev = args['dev'] == true;
    if (args.wasParsed('to') && args['rollback'] != true) {
      usageException('--to names the release --rollback goes back to; use them together.');
    }
    if (args['rollback'] == true && (dev || args['provider'] != 'server')) {
      usageException('--rollback switches a server back to an earlier release: use it with --provider server.');
    }
    if (dev || args['provider'] == 'server') {
      await _deployToServer(args, dev: dev);
      return;
    }
    if (args['watch'] == true) {
      usageException('--watch redeploys a server: use it with --dev or --provider server.');
    }
    final String? store = args['store'] as String?;
    // Refused rather than ignored: a --dry-run that a web deploy did not
    // honour would ship while the person thought they were looking.
    final List<String> misplaced = <String>[
      for (final String option in store == null ? _storeOnly : _hostOnly)
        if (args.wasParsed(option)) '--$option',
    ];
    final String? provider = args['provider'] as String?;
    if (provider == 'firebase') {
      usageException('--provider firebase could mean two things. Use '
          '--provider firebase-hosting for Firebase Hosting, or '
          '--store firebase-app-distribution for Firebase App Distribution.');
    }
    if (provider != null && !_providers.contains(provider)) {
      usageException('"$provider" is not a provider. The providers are '
          '${_providers.join(', ')}.');
    }
    if (misplaced.isNotEmpty) {
      usageException(store == null
          ? '${misplaced.join(', ')} only applies with --store.'
          : '--store deploys an application to a store, so '
              '${misplaced.join(', ')} does not apply to it.');
    }
    if (store != null) {
      // No production build and no secrets gate: a store artifact is built
      // by dartvel build for its target, and the secrets a server resolves at
      // runtime are not in the binary a store receives.
      exitCode = await _store.run(
        store: store,
        dryRun: args['dry-run'] == true,
        artifact: args['artifact'] as String?,
        cloud: args['cloud'] == true,
        cloudToken: args['cloud-token'] as String?,
      );
      return;
    }

    final target = argResults?['target'] as String;
    final shouldBuild = argResults?['build'] as bool;
    final verify = argResults?['verify'] as bool;

    final environment = argResults?['environment'] as String? ?? 'production';

    Logger.log('🚀 Deploying Dartvel project...');

    // Before the build, because a build that succeeds and a deploy that then
    // ships without a secret is worse than stopping early. The spec states
    // this as a guarantee: a secret forgotten in a new environment fails the
    // deploy rather than the first request that needs it.
    if (!_secretsResolve(environment)) {
      exitCode = 1;
      return;
    }

    if (argResults?['functions'] == true) {
      await _writeFunctionPlan(
        target: argResults?['function-target'] as String? ?? 'container',
      );
      return;
    }

    if (shouldBuild) {
      Logger.log('📦 Building for production...');
      final buildResult = await _processRun(
        'dart',
        [
          'run',
          'dartvel_cli:dartvel',
          'build',
          '--platform',
          // The server is the web-server build, which writes the backend
          // executable. There is no build platform named server.
          target == 'server' ? 'web-server' : target,
        ],
        runInShell: true,
      );

      if (buildResult.exitCode != 0) {
        Logger.log('❌ Build failed');
        exitCode = buildResult.exitCode;
        return;
      }
    }

    bool deployed = false;
    switch (provider) {
      case 'firebase-hosting':
        deployed = await _deployFirebase(target);
        break;
      case 'vercel':
        deployed = await _deployVercel(target);
        break;
      case 'netlify':
        deployed = await _deployNetlify(target);
        break;
      case 'cloudflare':
        deployed = await _deployCloudflare(target);
        break;
      default:
        Logger.log('ℹ️  No provider specified. Build completed.');
        Logger.log('   Deploy manually from build/ directory');
        deployed = false;
    }

    if (verify && deployed) {
      Logger.log('✅ Deployment complete!');
    }
  }

  /// `--dev` and `--provider server`: a web-server binary built and
  /// installed on a server target, once or after every edit (`--watch`).
  Future<void> _deployToServer(ArgResults args, {required bool dev}) async {
    final List<String> misplaced = <String>[
      for (final String option in <String>[..._storeOnly, 'store', 'functions', 'function-target'])
        if (args.wasParsed(option)) '--$option',
      if (dev && args.wasParsed('provider')) '--provider',
      if (args.wasParsed('target') && args['target'] != 'server') '--target ${args['target']}',
      if (args['rollback'] == true)
        for (final String option in <String>['watch', 'build', 'environment'])
          if (args.wasParsed(option)) '--$option',
    ];
    if (misplaced.isNotEmpty) {
      usageException('${dev ? '--dev' : '--provider server'} deploys a web-server binary to a server, '
          'so ${misplaced.join(', ')} does not apply to it.');
    }
    final String root = _root ?? Directory.current.path;
    final DVServerDeployTarget target;
    try {
      final Object? section = readPubspecYaml(root)?['dartvel'];
      target = dvServerDeployTarget(
        section is Map ? section.cast<Object?, Object?>() : const <Object?, Object?>{},
        dev: dev,
        projectRoot: root,
      );
    } on FormatException catch (error) {
      Logger.log('❌ ${error.message}');
      exitCode = 64; // EX_USAGE
      return;
    }
    if (args['rollback'] == true) {
      final String? to = args['to'] as String?;
      _out('⏪ Rolling ${target.url} back to ${to ?? 'the release that served before the current one'}');
      final DVServerDeployResult result = await (_serverRollback ?? _defaultServerRollback)(target, to);
      if (!result.ok) {
        Logger.log('❌ ${result.problem}');
        exitCode = 1;
        return;
      }
      exitCode = 0;
      _out('✅ ${target.url} serves ${p.basename(result.release ?? '')} again.');
      return;
    }
    final bool build = args['build'] == true;
    final List<String> buildArguments = <String>[
      'build',
      'web-server',
      if (dev) ...<String>['--profile', 'development'],
    ];
    final String environment = dev ? 'development' : (args['environment'] as String? ?? 'production');
    if (!dev && !_secretsResolve(environment)) {
      exitCode = 1;
      return;
    }

    Future<bool> once(String why) async {
      final Stopwatch clock = Stopwatch()..start();
      _out('🚀 $why: ${dev ? 'development' : 'release'} build for ${target.url}');
      if (build) {
        final int built = await (_buildRun ?? _defaultBuildRun(root))(buildArguments);
        if (built != 0) {
          Logger.log('❌ Build failed; nothing deployed.');
          exitCode = built;
          return false;
        }
      }
      final File binary = File(p.join(root, dvServerBinaryPath(windows: Platform.isWindows)));
      final DVBuildChangesReport? changes =
          DVBuildChangesReport.read(File(p.join(root, 'build', dvBuildChangesFile)));
      final double built = clock.elapsedMilliseconds / 1000;
      final DVServerDeployResult result = await (_serverDeploy ?? _defaultServerDeploy)(target, binary, changes);
      final double total = clock.elapsedMilliseconds / 1000;
      if (!result.ok) {
        Logger.log('❌ ${result.problem}');
        exitCode = 1;
        return false;
      }
      exitCode = 0;
      _out(result.unchanged
          ? '✅ ${target.url}: already live (build ${built.toStringAsFixed(1)} s, nothing to install).'
          : '✅ Live at ${target.url} in ${total.toStringAsFixed(1)} s '
              '(build ${built.toStringAsFixed(1)} s, install and restart ${(total - built).toStringAsFixed(1)} s'
              '${result.checkedRoutes.isEmpty ? '' : ', ${result.checkedRoutes.length} changed route(s) checked'}).');
      return true;
    }

    if (args['watch'] != true) {
      await once('Deploying');
      return;
    }
    // The first deploy is the watcher's first cycle: the sources are read
    // before it builds, so an edit saved during it is deployed next.
    final DVDeployWatch watch = DVDeployWatch(
      root: root,
      deployFirst: true,
      cycle: (List<String> changed) async {
        await once(changed.isEmpty
            ? 'Deploying'
            : '${changed.length == 1 ? changed.single : '${changed.length} files'} changed');
        if (changed.isEmpty) _out('👀 Watching ${p.basename(root)} for edits; Ctrl+C stops.');
      },
    );
    await watch.run(until: ProcessSignal.sigint.watch().first);
  }

  DVDeployBuildRun _defaultBuildRun(String root) => (List<String> arguments) async {
        final Process process = await Process.start(
          'dart',
          <String>['run', 'dartvel_cli:dartvel', ...arguments],
          workingDirectory: root,
          mode: ProcessStartMode.inheritStdio,
          runInShell: Platform.isWindows,
        );
        return process.exitCode;
      };

  Future<DVServerDeployResult> _defaultServerRollback(DVServerDeployTarget target, String? to) =>
      DVServerDeployer(target, out: _out).rollBack(to: to);

  Future<DVServerDeployResult> _defaultServerDeploy(
          DVServerDeployTarget target, File binary, DVBuildChangesReport? changes) =>
      DVServerDeployer(target, out: _out).deploy(binary, changes: changes);

  /// Writes one deployment artifact per backend function.
  ///
  /// Calling a cloud needs credentials this command does not have. Producing
  /// the artifacts does not, and that is the part that is wrong or right
  /// regardless of who runs it -- a handler name a provider rejects, a port
  /// the container never listens on, a manifest missing a function.
  Future<void> _writeFunctionPlan({required String target}) async {
    final root = Directory.current.path;
    final graph = await DartvelProjectGraph.build(
      root: root,
      pkgName: _packageName(root) ?? 'dartvel-app',
    );

    if (graph.functions.isEmpty) {
      Logger.log('No backend functions found. Nothing to deploy in function '
          'mode.');
      return;
    }

    final pubspec = File(p.join(root, 'pubspec.yaml'));
    final declared = pubspec.existsSync()
        ? dvParseSecretDeclarations(pubspec.readAsStringSync())
        : const <String, DVSecretDeclaration>{};

    final DVFunctionDeployPlan plan;
    try {
      plan = dvFunctionDeployPlan(
        functions: <DVDeployableFunction>[
          for (final fn in graph.functions)
            DVDeployableFunction(
              name: fn.name,
              method: fn.method,
              path: fn.path,
              source: fn.source,
            ),
        ],
        target: target,
        appName: _packageName(root) ?? 'dartvel-app',
        secretNames: declared.keys.toSet(),
      );
    } on ArgumentError catch (error) {
      Logger.error('   ${error.message}');
      exitCode = 1;
      return;
    }

    final outDir = Directory(p.join(root, 'build', 'deploy'))
      ..createSync(recursive: true);
    for (final entry in plan.files.entries) {
      File(p.join(outDir.path, entry.key)).writeAsStringSync(entry.value);
    }

    Logger.log('   ${plan.units.length} function(s) for $target:');
    for (final unit in plan.units) {
      Logger.log('     ${unit.function.method.padRight(6)} '
          '${unit.function.path}  →  ${unit.remoteName}');
    }
    Logger.log('   Wrote ${plan.files.length} file(s) to build/deploy/');
  }

  String? _packageName(String root) {
    final pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return null;
    final match = RegExp(r'^name:\s*(\S+)', multiLine: true)
        .firstMatch(pubspec.readAsStringSync());
    return match?.group(1);
  }

  /// Whether every secret this environment requires actually resolves.
  ///
  /// Asked of DVSecrets rather than answered here, so the gate and the
  /// process it gates cannot disagree about what counts as set. A value
  /// nothing supplies is one the deployed application would fail on at its
  /// first request.
  bool _secretsResolve(String environment) {
    final pubspec = File('pubspec.yaml');
    if (!pubspec.existsSync()) return true;

    final declared = dvParseSecretDeclarations(pubspec.readAsStringSync());
    if (declared.isEmpty) return true;

    final resolved = dvResolveSecrets(declared.keys);

    final problems = dvValidateEnvironment(
      declared: declared,
      environment: environment,
      resolved: resolved,
    );
    if (problems.isEmpty) return true;

    Logger.log('❌ $environment is missing ${problems.length} required '
        'secret(s):');
    for (final problem in problems) {
      Logger.error('   $problem');
    }
    return false;
  }

  Future<bool> _deployFirebase(String target) async {
    Logger.log('🔥 Deploying to Firebase...');

    final version =
        await _processRun('firebase', ['--version'], runInShell: true);
    if (version.exitCode != 0) {
      Logger.log(
        '❌ Firebase CLI not found. Install: npm install -g firebase-tools',
      );
      exitCode = version.exitCode;
      return false;
    }

    final result = await _processRun(
      'firebase',
      ['deploy', '--only', target == 'web' ? 'hosting' : 'functions'],
      runInShell: true,
    );
    _writeProcessResult(result);
    if (result.exitCode != 0) {
      Logger.log('❌ Firebase deployment failed');
      exitCode = result.exitCode;
      return false;
    }
    return true;
  }

  Future<bool> _deployVercel(String target) async {
    Logger.log('▲ Deploying to Vercel...');

    final result = await _processRun(
      'vercel',
      ['--prod'],
      runInShell: true,
    );
    _writeProcessResult(result);
    if (result.exitCode != 0) {
      Logger.log('❌ Vercel deployment failed');
      exitCode = result.exitCode;
      return false;
    }
    return true;
  }

  Future<bool> _deployNetlify(String target) async {
    Logger.log('🦙 Deploying to Netlify...');

    final result = await _processRun(
      'netlify',
      ['deploy', '--prod', '--dir=build/web'],
      runInShell: true,
    );
    _writeProcessResult(result);
    if (result.exitCode != 0) {
      Logger.log('❌ Netlify deployment failed');
      exitCode = result.exitCode;
      return false;
    }
    return true;
  }

  Future<bool> _deployCloudflare(String target) async {
    Logger.log('☁️  Deploying to Cloudflare Pages...');

    final result = await _processRun(
      'wrangler',
      ['pages', 'publish', 'build/web'],
      runInShell: true,
    );
    _writeProcessResult(result);
    if (result.exitCode != 0) {
      Logger.log('❌ Cloudflare Pages deployment failed');
      exitCode = result.exitCode;
      return false;
    }
    return true;
  }

  void _writeProcessResult(ProcessResult result) {
    stdout.write(result.stdout);
    stderr.write(result.stderr);
  }
}
