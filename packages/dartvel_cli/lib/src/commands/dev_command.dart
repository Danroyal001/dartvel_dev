import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:dartvel_core/config.dart' show dvWithPlatforms;
import 'package:dartvel_core/dartvel.dart'
    show DVAdminMount, DVCommand, DVCommandLine, DVCommandUsageError, DVPreviewAppLink, DVStudioDevGrant;
import 'package:watcher/watcher.dart';
import 'package:yaml/yaml.dart';

import '../agents/agent_docs.dart';
import '../agents/architecture_docs.dart';
import '../config/dartvel_config.dart';
import '../doctor/pubspec_overrides_check.dart';
import '../build/app_entry.dart';
import '../build/release_server.dart';
import '../devclient/android_dev_client.dart';
import '../devclient/dev_client_attach.dart';
import '../devclient/backend_hot_reload.dart';
import '../devclient/dev_client_server.dart';
import '../devclient/dev_preview_link.dart';
import '../generators/routes_generator.dart';
import '../utils/build_runner.dart';
import '../utils/lan_address.dart';
import '../utils/linux_utils.dart';
import '../build/build_target.dart';
import '../build/dev_studio.dart';
import 'db_command.dart' show dvDatabaseSettings;
import '../build/display_settings.dart';
import '../build/lazy_backfill_setting.dart';
import '../build/target_packages.dart';
import 'build_command.dart' show dvTargetContextFor;
import '../build/platform_scaffold.dart';
import '../build/seo_head.dart';
import '../utils/logger.dart';
import 'dv_command_adapter.dart';

/// `dartvel dev`. A generation input: `dartvel routes`, run over this
/// package, lowers it into lib/dartvel_client/commands.g.dart.
@DVCommand(
  description: 'Run the Dartvel development server and Flutter app. (Aliases: run, start)',
  invocation: 'dartvel dev [arguments]',
  aliases: <String>['run', 'start'],
)
// ignore: unused_element -- read by the generator, never called here.
Future<void> _dev(
  List<String> target, {
  @DVCommand.option(abbr: 'd', help: 'Target device id or name (prefixes allowed)') String? device,
  @DVCommand.option(help: 'Serve the existing production build locally (build/web), without hot reload')
  bool release = false,
  @DVCommand.option(abbr: 'p', help: 'With --release: port to serve on') String port = '8080',
  @DVCommand.option(help: 'With --release: host to bind to') String host = '127.0.0.1',
  @DVCommand.option(help: 'Build in profile mode') bool profile = false,
  @DVCommand.option(help: 'Build in debug mode') bool debug = false,
  @DVCommand.option(help: 'Pass additional dart-defines to Flutter') List<String> dartDefine = const <String>[],
  @DVCommand.option(help: 'Pass dart-define-from-file to Flutter') List<String> dartDefineFromFile = const <String>[],
  @DVCommand.option(help: 'Select web renderer (auto, html, canvaskit)') String? webRenderer,
  @DVCommand.option(help: 'Hostname for the Flutter web-server device') String? webHostname,
  @DVCommand.option(help: 'Port for the Flutter web-server device') String? webPort,
  @DVCommand.option(abbr: 'v', help: 'Verbose output') bool verbose = false,
  @DVCommand.option(
    help: 'Port development builds pair on. debug development serves '
        'pairing: it prints a QR code to scan with a development build '
        '(dartvel build <target> --profile development) and hot reloads '
        'every paired device on save.',
  )
  String pairingPort = '8787',
  // The project; the working directory when absent. Set by the host (a test,
  // dartvel preview), never the line.
  @DVCommand.option(fromHost: true) String? root,
  DVCommandLine? line,
}) =>
    DartvelDev(
      root: root,
      targets: target,
      line: line!,
      device: device,
      release: release,
      port: port,
      host: host,
      profile: profile,
      debug: debug,
      dartDefine: dartDefine,
      dartDefineFromFile: dartDefineFromFile,
      webRenderer: webRenderer,
      webHostname: webHostname,
      webPort: webPort,
      verbose: verbose,
      pairingPort: pairingPort,
    ).run();

/// `dartvel dev` (and `run`, `start`), registered from the generated table.
/// [root] is the project; the working directory when null.
class DevCommand extends DVCommandAdapter {
  DevCommand({String? root})
      : super(dvGeneratedCommand('dev'), presets: <String, Object>{if (root != null) 'root': root});
}

/// The work behind `dartvel dev`, with the options it was given.
class DartvelDev {
  DartvelDev({
    this.root,
    required this.targets,
    required this.line,
    this.device,
    this.release = false,
    this.port = '8080',
    this.host = '127.0.0.1',
    this.profile = false,
    this.debug = false,
    this.dartDefine = const <String>[],
    this.dartDefineFromFile = const <String>[],
    this.webRenderer,
    this.webHostname,
    this.webPort,
    this.verbose = false,
    this.pairingPort = '8787',
  });

  final String? root;
  final List<String> targets;
  final DVCommandLine line;
  final String? device;
  final bool release;
  final String port;
  final String host;
  final bool profile;
  final bool debug;
  final List<String> dartDefine;
  final List<String> dartDefineFromFile;
  final String? webRenderer;
  final String? webHostname;
  final String? webPort;
  final bool verbose;
  final String pairingPort;

  Future<void> run() async {
    final root = this.root ?? Directory.current.path;
    // `dartvel dev <target>`: a target a package provides that has a
    // development loop of its own. Without the package it is refused, saying
    // how to get it, as `dartvel build <target>` is.
    final String? targetName = targets.length == 1 ? targets.single : null;
    if (targets.length > 1 || (targetName != null && !dvIsPackageTarget(targetName))) {
      throw DVCommandUsageError('Unexpected arguments: ${targets.join(' ')}');
    }
    final DVBuildTarget? devTarget =
        targetName == null ? null : DVBuildTargets.lookup(targetName);
    if (targetName != null && devTarget == null) {
      final DVTargetPackage? provider = dvTargetPackageFor(root, targetName);
      if (provider != null && !dvIsDelegatedRun()) {
        exitCode = await dvDelegateToTargetPackage(
            provider, <String>['dev', ...line.arguments],
            projectRoot: root);
        return;
      }
      Logger.log('❌ ${dvTargetRefusal(targetName)}');
      exitCode = 69; // EX_UNAVAILABLE
      return;
    }
    if (devTarget != null && devTarget.devDevice == null) {
      throw DVCommandUsageError('${devTarget.name} has no development loop; build it with dartvel build ${devTarget.name}.');
    }

    // Every check that can reject the invocation, before anything is written.
    // A command that fixed a project's documentation and then complained about
    // its arguments has half-run, and the half it ran is the half that cannot
    // be undone from the command line.
    var releaseHost = '127.0.0.1';
    int? releasePort;
    if (release) {
      final incompatible = [
        for (final option in ['device', 'profile', 'debug', 'dart-define',
          'dart-define-from-file', 'web-renderer', 'web-hostname', 'web-port', 'pairing-port'])
          if (line.wasGiven(option)) '--$option',
      ];
      if (incompatible.isNotEmpty) throw DVCommandUsageError('--release serves the existing build; it cannot use ${incompatible.join(', ')}.');
      releasePort = int.tryParse(port);
      if (releasePort == null || releasePort < 0 || releasePort > 65535) throw DVCommandUsageError('--port must be between 0 and 65535.');
      releaseHost = host;
    } else if (line.wasGiven('host') || line.wasGiven('port')) {
      throw DVCommandUsageError('--host and --port require --release; use --web-hostname and --web-port for development.');
    }

    // Keep the project's agent rules matched to the Dartvel it is running.
    // This is the half that has to be automatic: a block written at create and
    // never refreshed names the API as it was on the day the project was made,
    // which is how an agent ends up writing code against a version that has
    // since moved. It runs before anything else that runs, so the rules are in
    // place whatever else the developer does next -- including
    // `dartvel dev --release`, which is still `dartvel dev`.
    final agentDocs = await dvSyncAgentDocs(root: root);
    if (agentDocs.isQuiet) {
      // Nothing to say. Saying "agent rules updated" on every start teaches
      // people to ignore the line that matters when it does change.
    } else if (agentDocs.failed.isNotEmpty) {
      Logger.log(
          '⚠️  Could not refresh ${agentDocs.failed.join(', ')}. The files are unchanged and still have their old text.');
    } else {
      Logger.log(
          '🤖 Agent rules updated for Dartvel ${agentDocs.version}: ${agentDocs.allWritten.join(', ')}');
    }

    final archDocs = await dvSyncArchitectureDocs(root: root);
    if (archDocs.isQuiet) {
      // Quiet refresh; nothing to say.
    } else if (archDocs.failed.isNotEmpty) {
      Logger.log(
          '⚠️  Could not refresh architecture docs. The files are unchanged.');
    } else {
      Logger.log(
          '📘 Architecture docs updated: ${[...archDocs.created, ...archDocs.updated].join(', ')}');
    }

    // pub reads the overrides in pubspec_overrides.yaml in place of the
    // pubspec's, and says nothing about the ones it dropped.
    for (final String line in DVPubspecOverridesCheck.run(root).lines) {
      Logger.log('⚠ $line');
    }

    if (release) {
      await dvServeRelease(
          root: root, host: releaseHost, port: releasePort!);
      return;
    }

    await generate(root_: root);

    // Ensure a dev server entry under .dart_tool
    final toolDir = Directory(p.join(root, '.dart_tool'))
      ..createSync(recursive: true);
    final devServer = File(p.join(toolDir.path, 'dartvel_dev_server.dart'));
    // Always rewrite to ensure latest runtime (switch from shelf to dartvel_shelf)
    //
    // Studio is the app's own route at the admin mount, as in a deployment.
    // This backend answers its API, over the data dev writes into .dart_tool,
    // to the browser that opens the development grant's link: dev has the
    // project's data and nobody to grant.
    final Object? dartvelSection = _dartvelSection(root);
    final DVAdminMount studioMount = dvDevStudioMount(dartvelSection);
    final String studioRoot =
        p.join(toolDir.path, 'dartvel_studio', 'data');
    final DVStudioDevGrant studioGrant = DVStudioDevGrant.generate();
    // The project's SQLite file when DATABASE_URL is not set, as
    // `dartvel db migrate` and `dartvel dev --release` use it.
    final ({String provider, String path}) database = dvDatabaseSettings(root);
    devServer.writeAsStringSync(dvDevServerSource(
        admin: studioMount,
        adminRoot: studioRoot,
        projectRoot: root,
        sqliteFile: database.provider != 'sqlite'
            ? null
            : p.isAbsolute(database.path)
                ? database.path
                : p.join(root, database.path)));
    // The project graph beside Studio, as a build writes it, so the Site map
    // and Pages list the compiled routes on a development server too.
    await dvWriteDevStudioGraph(root: root, adminRoot: studioRoot);

    // Start processes: build_runner + backend + flutter
    Process? buildRunnerP;
    Process? backP;
    // The backend's VM service, for hot reloading a backend function edit
    // in place (backend_hot_reload.dart), and the generated backend it runs.
    Uri? backendService;
    Map<String, String> backendGenerated = const <String, String>{};
    void watchBackend(String line) {
      backendService ??= dvVmServiceWebSocket(line);
    }

    // Kept so a restart starts the backend the same way the first start did.
    Map<String, String>? backendEnv;
    Process? flutterP;

    // Run optional user-configured builders after Dartvel's own generation.
    if (hasBuildRunnerDependency(root)) {
      Logger.log('📦 Starting build_runner watch...');
      try {
        buildRunnerP = await _spawn(
            'dart',
            ['run', 'build_runner', 'watch', '--delete-conflicting-outputs'],
            'build_runner');
      } catch (_) {
        Logger.log('⚠️  build_runner could not start');
      }
    } else {
      Logger.log(
        '📦 No build_runner dependency declared; nothing further to watch.',
      );
    }

    // Build flutter args
    final flutterArgs = <String>['run'];
    // The generated entry, which keeps the process's arguments for DV.run().
    final String? appEntry = dvAppEntryTarget(root);
    if (appEntry != null) flutterArgs.addAll(<String>['--target', appEntry]);
    final explicitDevice = this.device ?? devTarget?.devDevice ??
        Platform.environment['DARTVEL_DEVICE'];
    // Pairing is always served, so a development build can pair whether or
    // not anything is connected here. The local app runs as it always did
    // when there is a device to run it on; with none, pairing is the loop.
    final config = await DartvelConfig.load(Directory(root));
    if (devTarget != null && !await devTarget.prepareDev(dvTargetContextFor(root))) {
      exitCode = 1;
      return;
    }
    final attached = <DVDevClientAttach>{};
    final DVDevClientBundleServer? devClient =
        await _startDevClient(root, attached);

    String? deviceOpt = explicitDevice;
    List<Map<String, Object?>> detected = const <Map<String, Object?>>[];
    if (deviceOpt == null || deviceOpt.isEmpty) {
      try {
        final proc = await Process.run('flutter', ['devices', '--machine'],
            runInShell: true);
        final out = (proc.stdout as String).toString().trim();
        if (out.isNotEmpty) {
          detected = <Map<String, Object?>>[
            for (final Object? d in jsonDecode(out) as List<Object?>)
              if (d is Map) d.cast<String, Object?>(),
          ];
        }
      } catch (_) {}
      bool interactive = false;
      try {
        interactive = stdin.hasTerminal;
      } catch (_) {}
      deviceOpt = dvDevLocalDevice(
        named: null,
        detected: detected,
        interactive: interactive,
        choose: _chooseDevice,
      );
      if (deviceOpt == null) {
        Logger.log(detected.isEmpty
            ? '[dev] No device to run the app on here; serving pairing. Pass '
                '-d chrome, -d linux, etc. to run one as well.'
            : '[dev] Several devices and no terminal to choose one at; '
                'serving pairing. Pass -d to run the app on one as well.');
      }
    }
    final runLocalApp = deviceOpt != null && deviceOpt.isNotEmpty;
    if (runLocalApp &&
        (explicitDevice == null || explicitDevice.isEmpty) &&
        _shouldUseWebServerByDefault(deviceOpt)) {
      deviceOpt = 'web-server';
      Logger.log(
          'Headless Linux detected; defaulting to Flutter web-server. Pass -d linux to run the desktop target.');
    }
    if (runLocalApp) {
      final targetPlatform =
          dvPlatformForDevice(deviceOpt!, detected: detected);
      if (targetPlatform != null) {
        await dvEnsurePlatformScaffold(root: root, platform: targetPlatform);
      }
    }
    if (deviceOpt != null && deviceOpt.isNotEmpty) {
      flutterArgs.addAll(['-d', deviceOpt]);
    }
    // The dev server serves web/index.html straight from the project, so a
    // build-time fix would leave `dartvel run web` -- the mode a developer is
    // actually looking at when they check a layout on a phone -- laying out at
    // 980 CSS pixels and scaling down.
    if (deviceOpt != null && deviceOpt.contains('web') ||
        deviceOpt == 'chrome') {
      if (dvEnsureProjectViewport(root)) {
        Logger.log('Added a viewport meta to web/index.html.');
      }
    }
    if (profile) flutterArgs.add('--profile');
    if (debug) flutterArgs.add('--debug');
    for (final dd
        in dartDefine) {
      flutterArgs.addAll(['--dart-define', dd]);
    }
    for (final ddf in dartDefineFromFile) {
      flutterArgs.addAll(['--dart-define-from-file', ddf]);
    }
    final webRenderer = this.webRenderer;
    if (webRenderer != null && webRenderer.isNotEmpty) {
      flutterArgs.addAll(['--web-renderer', webRenderer]);
    }
    final webTarget = _isWebServerDevice(deviceOpt);
    // Studio's routes, in a web app: the app's own development server then
    // passes Studio's API through to the backend, so Studio in the app talks
    // to its own origin, with the grant's cookie.
    final bool studioInApp = studioMount.enabled &&
        runLocalApp &&
        (webTarget || deviceOpt == 'chrome');
    flutterArgs.addAll(dvDevStudioFlutterArgs(studioMount, web: studioInApp));
    // The same dartvel.display defines a build passes, so dev draws the app
    // at the size the release will.
    flutterArgs.addAll(dvDisplayDefines(dvReadDartvelSection(root)));
    flutterArgs.addAll(dvLazyBackfillDefines(dvReadDartvelSection(root)));
    if (studioInApp) {
      final File webDevConfig = File(p.join(root, 'web_dev_config.yaml'));
      final String? proxy = dvDevStudioProxyConfig(
        studioMount,
        backendPort: config.backendPort,
        existing:
            webDevConfig.existsSync() ? webDevConfig.readAsStringSync() : null,
      );
      if (proxy != null) {
        webDevConfig.writeAsStringSync(proxy);
      } else {
        Logger.log('[dev] web_dev_config.yaml is your own, so Studio needs a '
            'proxy rule in it: prefix "${studioMount.path}/api/" to target '
            '"http://localhost:${config.backendPort}/".');
      }
    }
    final webHostname = this.webHostname ??
        Platform.environment['DARTVEL_WEB_HOST'] ??
        (webTarget ? '0.0.0.0' : null);
    final webPortInput = this.webPort ??
        Platform.environment['DARTVEL_WEB_PORT'];
    int? webPort;
    // The web build's address on the network, for the Dartvel Preview link.
    Uri? lanWebUrl;
    if (webTarget || studioInApp) {
      webPort = await _resolveWebPort(webPortInput);
      if (webHostname != null && webHostname.isNotEmpty) {
        flutterArgs.addAll(['--web-hostname', webHostname]);
      }
      flutterArgs.addAll(['--web-port', webPort.toString()]);
      Logger.log('Dartvel web-server device selected.');
      Logger.log('Dartvel web app local URL: http://localhost:$webPort');
      final lanUrl = dvLanPreviewUrl(
        bindHost: webHostname ?? '0.0.0.0',
        port: webPort,
        lanHost: await dvDetectLanHost(),
      );
      lanWebUrl = lanUrl;
      if (lanUrl != null) {
        _printQr('Open it on a phone on the same network:', lanUrl.toString());
      } else {
        Logger.log('The web server is bound to $webHostname, so no phone can '
            'reach it. Pass --web-hostname 0.0.0.0 to serve it on the LAN.');
      }
      final forwardedHost = Platform.environment['CODESPACE_NAME'];
      final forwardedDomain =
          Platform.environment['GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN'];
      if (forwardedHost != null &&
          forwardedHost.isNotEmpty &&
          forwardedDomain != null &&
          forwardedDomain.isNotEmpty) {
        Logger.log(
          'Dartvel web app forwarded URL: https://$forwardedHost-$webPort.$forwardedDomain',
        );
      }
    }
    if (verbose) flutterArgs.add('-v');

    // Dartvel Preview: one code that runs this project in the Preview app,
    // by its pairing on a device that can run code and by its web build
    // where it cannot.
    final Object? pubspecName = readPubspecYaml(root)?['name'];
    final DVPreviewAppLink? previewLink = dvDevPreviewLink(
      name: pubspecName is String ? pubspecName : null,
      pairing: devClient?.pairing.link,
      web: lanWebUrl,
    );
    if (previewLink != null) {
      _printQr('Open it in Dartvel Preview:', previewLink.toString());
    }

    final targetIsLinux = isLinuxDevice(deviceOpt);
    if (targetIsLinux) {
      await ensureLinuxDependencies();
    }

    Logger.log('dartvel dev: starting backend and Flutter app...');
    try {
      // Try to locate native dartvel_shelf library and pass via env for backend
      Map<String, String>? extraEnv;
      try {
        String libName;
        if (Platform.isLinux) {
          libName = 'libdartvel_shelf.so';
        } else if (Platform.isMacOS) {
          libName = 'libdartvel_shelf.dylib';
        } else if (Platform.isWindows) {
          libName = 'dartvel_shelf.dll';
        } else {
          libName = 'libdartvel_shelf.so';
        }
        final candidates = <String>[
          p.join(root, libName),
          p.normalize(p.join(root,
              '../../packages/dartvel_shelf/rust/target/release', libName)),
          p.normalize(p.join(
              root, '../packages/dartvel_shelf/rust/target/release', libName)),
          p.normalize(p.join(
              root, 'packages/dartvel_shelf/rust/target/release', libName)),
        ];
        for (final c in candidates) {
          if (File(c).existsSync()) {
            extraEnv = {'DARTVEL_SHELF_LIB': c};
            break;
          }
        }
      } catch (_) {}
      // Always add debug env that helps diagnose native crashes
      extraEnv = {
        ...?extraEnv,
        'RUST_BACKTRACE': '1',
        'MALLOC_CHECK_': '3',
        ...dvDevBackendEnvironment(Platform.environment,
            studioDevGrant: studioMount.enabled ? studioGrant : null),
      };
      backendEnv = extraEnv;
      backendGenerated = dvGeneratedBackendDigests(root);
      backP = await _spawn(
          'dart', ['run', ...dvBackendVmServiceFlags, '.dart_tool/dartvel_dev_server.dart'], 'backend',
          extraEnv: extraEnv, onLine: watchBackend);
    } catch (_) {
      Logger.log('WARN: failed to start backend');
    }
    if (studioInApp && webPort != null) {
      Logger.log(
        '[dev] Studio: ${dvDevStudioLink('http://localhost:$webPort', studioMount, studioGrant)} '
        '(only the browser that opens this link gets in).',
      );
    } else if (studioMount.enabled) {
      Logger.log('[dev] Studio is a route of the web app: run it with '
          '-d web-server or -d chrome to open it.');
    }
    try {
      Map<String, String> flutterEnv = const {};
      if (targetIsLinux) {
        flutterEnv = await flutterEnvOverrides();
        await resetFlutterLinuxBuildArtifacts(root, flutterEnv);
      }
      if (runLocalApp) {
        flutterP = await _spawn('flutter', flutterArgs, 'flutter',
            extraEnv: flutterEnv.isEmpty ? null : flutterEnv);
      }
    } catch (_) {
      Logger.log(
          'WARN: failed to start Flutter app. Ensure Flutter SDK is installed.');
    }

    // Wire stdin to Flutter for hot reload commands, and r/R to every paired
    // device.
    if (flutterP != null || devClient != null) {
      try {
        stdin.listen((data) {
          try {
            flutterP?.stdin.add(data);
          } catch (_) {}
          final typed = utf8.decode(data, allowMalformed: true);
          if (typed.contains('R')) {
            for (final a in attached) {
              unawaited(a.reload(full: true, reason: 'dartvel dev: R'));
            }
          } else if (typed.contains('r')) {
            for (final a in attached) {
              unawaited(a.reload(reason: 'dartvel dev: r'));
            }
          }
        });
      } catch (_) {}
    }

    // Keep generated code, the app, the backend and the Rust runtime in step
    // while the loop runs. This used to be `dartvel watch`, a separate command
    // aliased `hotreload` that never asked Flutter to reload anything — so the
    // command that sounded like it handled reloading was the one that did not,
    // and editing a page during `dartvel dev` left the router stale.
    final watchSubscriptions = _startWatching(
      root: root,
      config: config,
      regenerate: () async {
        Logger.log('[dev] regenerating...');
        try {
          await generate(root_: root);
          await dvWriteDevStudioGraph(root: root, adminRoot: studioRoot);
        } catch (e) {
          Logger.log('[dev] generation failed: $e');
        }
      },
      hotReloadFlutter: () {
        // Flutter's own hot reload, not a rebuild. This is the whole reason
        // the loop feels instant.
        try {
          flutterP?.stdin.write('r');
        } catch (_) {}
        for (final a in attached) {
          unawaited(a.reload());
        }
      },
      restartBackend: () async {
        // A function body (or a helper it imports) reloads into the running
        // backend; a change to the route table, the boot or the set of
        // functions, or a reload the VM refuses, restarts it.
        final Map<String, String> generated = dvGeneratedBackendDigests(root);
        final Uri? service = backendService;
        if (backP != null && service != null && dvBackendChangeReloads(backendGenerated, generated)) {
          final Stopwatch clock = Stopwatch()..start();
          final DVBackendReload reload = await dvHotReloadBackend(service);
          if (reload.ok) {
            backendGenerated = generated;
            Logger.log('[dev] backend hot reloaded in ${(clock.elapsedMilliseconds / 1000).toStringAsFixed(1)} s');
            return;
          }
          Logger.log('[dev] backend hot reload failed (${reload.message}); restarting it');
        }
        Logger.log('[dev] restarting backend...');
        backP?.kill();
        backendService = null;
        backendGenerated = generated;
        try {
          backP = await _spawn(
              'dart', ['run', ...dvBackendVmServiceFlags, '.dart_tool/dartvel_dev_server.dart'], 'backend',
              extraEnv: backendEnv, onLine: watchBackend);
        } catch (_) {
          Logger.log('[dev] backend failed to restart');
        }
      },
      rebuildNative: () async {
        Logger.log('[dev] rebuilding the native runtime...');
        final rust = p.join(root, 'packages/dartvel_shelf/rust');
        if (!Directory(rust).existsSync()) return;
        final build = await Process.run(
            'cargo', <String>['build', '--release'],
            workingDirectory: rust);
        if (build.exitCode != 0) {
          Logger.log('[dev] cargo build failed:\n${build.stderr}');
        }
      },
    );

    await dvDevWaitForExit(
      buildRunner: buildRunnerP?.exitCode,
      backend: backP?.exitCode,
      localApp: flutterP?.exitCode,
      pairing: devClient != null,
      interrupted: ProcessSignal.sigint.watch().first,
      log: Logger.log,
    );

    for (final subscription in watchSubscriptions) {
      await subscription.cancel();
    }
    for (final a in attached.toList()) {
      await a.stop();
    }
    await devClient?.close();
  }

  /// Starts the dev-client bundle server and prints the link to pair with.
  ///
  /// A failure to start is reported and the loop carries on: the app on
  /// this machine does not need it.
  Future<DVDevClientBundleServer?> _startDevClient(
      String root, Set<DVDevClientAttach> attached) async {
    // What attach is given with -t, so a hot restart comes back through the
    // tunnel. The same file the development build was built from; written
    // here too, because the build may have run on another machine.
    final Object? declared = readPubspecYaml(root)?['name'];
    final name = declared is String && declared.isNotEmpty ? declared : null;
    if (name != null) {
      File(p.join(root, dvDevelopmentEntrypoint))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(dvDevelopmentEntrypointSource(package: name));
    }
    final port =
        int.tryParse(pairingPort) ?? 8787;
    String branch = 'HEAD';
    try {
      final result = await Process.run(
          'git', <String>['rev-parse', '--abbrev-ref', 'HEAD'],
          workingDirectory: root);
      if (result.exitCode == 0) branch = '${result.stdout}'.trim();
    } catch (_) {}
    try {
      final server = await DVDevClientBundleServer.start(
        root: root,
        branch: branch,
        port: port,
        onDevice: (device) async {
          final tag = 'device ${device.address}';
          Logger.log('[$tag] paired (${device.manifest.target}); attaching...');
          try {
            final attach = await DVDevClientAttach.start(
              debugUrl: device.debugUrl,
              root: root,
              log: (line) => stdout.writeln('[$tag] $line'),
            );
            attached.add(attach);
            unawaited(attach.exitCode.then((_) {
              attached.remove(attach);
              Logger.log('[$tag] detached');
            }));
            unawaited(device.closed.then((_) => attach.stop()));
          } catch (error) {
            Logger.log('[$tag] flutter attach did not start: $error');
          }
        },
      );
      Logger.log('Pairing: serving $branch on port ${server.port}.');
      _printQr('Scan with the camera on a device running a development build:',
          server.pairing.link.toString());
      return server;
    } catch (error) {
      Logger.log('WARN: pairing did not start, so no development build '
          'can pair with this run: $error');
      return null;
    }
  }

  /// Asks at the terminal which of [devices] to run the app on.
  static String? _chooseDevice(List<Map<String, Object?>> devices) {
    Logger.log('Multiple devices detected. Select a device:');
    for (var i = 0; i < devices.length; i++) {
      final m = devices[i];
      final id = (m['id'] ?? '').toString();
      final name = (m['name'] ?? '').toString();
      final plat = (m['targetPlatform'] ?? '').toString();
      Logger.log('  [${i + 1}] $name • $id • $plat');
    }
    stdout.write('Enter number or device id (default 1): ');
    final sel = stdin.readLineSync()?.trim() ?? '';
    if (sel.isEmpty) return devices.first['id']?.toString();
    final n = int.tryParse(sel);
    if (n != null && n >= 1 && n <= devices.length) {
      return devices[n - 1]['id']?.toString();
    }
    // Assume the user typed a device id.
    return sel;
  }

  /// A heading, a QR code and the link, unprefixed so the code stays square.
  void _printQr(String heading, String link) {
    Logger.log(heading);
    for (final line in dvQrBlock(
      heading: '',
      link: link,
      ansi: stdout.hasTerminal && stdout.supportsAnsiEscapes,
    ).skip(1)) {
      stdout.writeln(line);
    }
  }

  /// Watches the configured sources and runs only the actions a change needs.
  ///
  /// Two things keep this cheap. Events are debounced, because a single save
  /// produces several and a formatter produces more. And each path's content is
  /// digested, so a touched-but-identical file does nothing — editors save on
  /// focus loss and build tools stamp mtimes, and acting on the event rather
  /// than the content restarts a backend for a stray save.
  List<StreamSubscription<WatchEvent>> _startWatching({
    required String root,
    required DartvelConfig config,
    required Future<void> Function() regenerate,
    required void Function() hotReloadFlutter,
    required Future<void> Function() restartBackend,
    required Future<void> Function() rebuildNative,
  }) {
    final targets = dartvelWatchTargets(
      root: root,
      pagesDir: config.pagesDir,
      backendDir: config.backendDir,
      envFiles: config.envFiles,
    );

    final digests = <String, String>{};
    final subscriptions = <StreamSubscription<WatchEvent>>[];
    Timer? debounce;
    final pending = <DevChangeAction>{};

    Future<void> flush() async {
      final actions = Set<DevChangeAction>.from(pending);
      pending.clear();
      if (actions.isEmpty) return;

      // Order matters: generate before reloading, and rebuild the native
      // runtime before restarting the process that loads it.
      if (actions.contains(DevChangeAction.regenerate)) await regenerate();
      if (actions.contains(DevChangeAction.rebuildNative)) await rebuildNative();
      if (actions.contains(DevChangeAction.restartBackend)) {
        await restartBackend();
      }
      if (actions.contains(DevChangeAction.hotReloadFlutter)) {
        hotReloadFlutter();
      }
    }

    for (final target in targets) {
      final entity = target.isDirectory
          ? Directory(target.path) as FileSystemEntity
          : File(target.path);
      if (!entity.existsSync()) continue;

      final watcher = target.isDirectory
          ? DirectoryWatcher(target.path) as Watcher
          : FileWatcher(target.path);

      subscriptions.add(watcher.events.listen((WatchEvent event) {
        if (!target.accepts(event.path)) return;
        final digest = _digestOf(event.path);
        if (digest != null &&
            !dartvelChangeIsMeaningful(
              previousDigest: digests[event.path],
              currentDigest: digest,
            )) {
          return;
        }
        if (digest != null) digests[event.path] = digest;

        pending.addAll(target.actions);
        debounce?.cancel();
        debounce = Timer(const Duration(milliseconds: 250), () {
          unawaited(flush());
        });
      }));
    }

    return subscriptions;
  }

  /// A content digest, or null when the file cannot be read.
  ///
  /// Null means "cannot tell", and the caller treats that as a change: failing
  /// to reload is worse than reloading unnecessarily.
  String? _digestOf(String path) {
    try {
      final file = File(path);
      if (!file.existsSync()) return null;
      return md5.convert(file.readAsBytesSync()).toString();
    } catch (_) {
      return null;
    }
  }

  Future<Process> _spawn(String exe, List<String> args, String tag,
      {Map<String, String>? extraEnv, void Function(String line)? onLine}) async {
    final env = <String, String>{...Platform.environment, ...?extraEnv};
    final p = await Process.start(
      exe,
      args,
      runInShell: true,
      environment: env,
      includeParentEnvironment: true,
    );
    // Prefix logs with tag
    void pipe(Stream<List<int>> s, IOSink out) {
      s
          .transform(const SystemEncoding().decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              onLine?.call(line);
              out.writeln('[$tag] $line');
            },
            onError: (e) => out.writeln('[$tag][err] $e'),
          );
    }

    pipe(p.stdout, stdout);
    pipe(p.stderr, stderr);
    unawaited(p.exitCode.then((code) {
      stdout.writeln('[$tag] exited with code $code');
    }));
    return p;
  }

  bool _isWebServerDevice(String? deviceId) {
    final normalized = deviceId?.trim().toLowerCase();
    return normalized == 'web-server' || normalized == 'web_server';
  }

  bool _shouldUseWebServerByDefault(String? deviceId) {
    final normalized = deviceId?.trim().toLowerCase();
    final onlyLinuxDevice = normalized == 'linux';
    final hasDisplay = (Platform.environment['DISPLAY'] ?? '').isNotEmpty ||
        (Platform.environment['WAYLAND_DISPLAY'] ?? '').isNotEmpty;
    return Platform.isLinux && onlyLinuxDevice && !hasDisplay;
  }

  Future<int> _resolveWebPort(String? requestedPort) async {
    final parsed = int.tryParse(requestedPort ?? '');
    if (parsed != null && parsed > 0 && parsed <= 65535) {
      return parsed;
    }
    const firstPort = 8080;
    for (var port = firstPort; port < firstPort + 50; port++) {
      if (await _isPortAvailable(port)) {
        return port;
      }
    }
    return 0;
  }

  Future<bool> _isPortAvailable(int port) async {
    ServerSocket? socket;
    try {
      socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
      return true;
    } catch (_) {
      return false;
    } finally {
      await socket?.close();
    }
  }
}

/// The device `dartvel dev` runs the local app on, or null for none.
///
/// [named] is `-d` or DARTVEL_DEVICE and wins. Otherwise the one device
/// [detected] is used, as `flutter run` would; several are chosen from with
/// [choose] at a terminal, and with nobody to ask none is picked -- a prompt
/// read from a pipe waits forever, and a guess can install over the
/// development build paired on a connected phone. With no device at all the
/// answer is null and pairing is what `dartvel dev` serves.
String? dvDevLocalDevice({
  required String? named,
  required List<Map<String, Object?>> detected,
  required bool interactive,
  String? Function(List<Map<String, Object?>> devices)? choose,
}) {
  if (named != null && named.isNotEmpty) return named;
  if (detected.isEmpty) return null;
  if (detected.length == 1) {
    final String id = (detected.first['id'] ?? '').toString();
    return id.isEmpty ? null : id;
  }
  if (!interactive || choose == null) return null;
  final String? chosen = choose(detected);
  return chosen == null || chosen.isEmpty ? null : chosen;
}

/// Waits for `dartvel dev` to be over.
///
/// While [pairing] is served it runs until [interrupted]: the local app
/// quitting or a backend that failed to compile leaves paired devices still
/// worth reloading, and the next save restarts the backend. Without pairing
/// it ends as it always did, when build_runner, the backend or the local app
/// exits.
Future<void> dvDevWaitForExit({
  Future<int>? buildRunner,
  Future<int>? backend,
  Future<int>? localApp,
  required bool pairing,
  required Future<void> interrupted,
  void Function(String line)? log,
}) async {
  if (pairing) {
    unawaited(localApp?.then((int code) {
      log?.call('[dev] the local app exited ($code); still serving paired '
          'development builds. Ctrl+C to stop.');
    }));
    await interrupted;
    return;
  }
  final List<Future<Object?>> ends = <Future<Object?>>[
    if (buildRunner != null) buildRunner,
    if (backend != null) backend,
    if (localApp != null) localApp,
  ];
  if (ends.isEmpty) return;
  await Future.any(<Future<Object?>>[...ends, interrupted]);
}

/// What a change under a watched path has to set off.
///
/// Separate actions rather than one "reload everything", because reloading
/// what did not change is the difference between a loop that keeps up with
/// typing and one that does not. A widget edit should not restart a server; a
/// Rust edit should not disturb the Flutter app.
enum DevChangeAction {
  /// Re-run route, client and config generation.
  regenerate,

  /// Ask the running `flutter run` to hot reload, by sending it `r`.
  ///
  /// Flutter's own mechanism, deliberately. Rebuilding to show a changed
  /// widget would throw away the thing that makes this fast.
  hotReloadFlutter,

  /// Bring the backend up to date: hot reloaded in place when only backend
  /// function bodies changed (backend_hot_reload.dart), stopped and started
  /// otherwise, since the generated route table it serves is built at
  /// startup.
  restartBackend,

  /// Rebuild the Rust runtime the backend loads.
  rebuildNative,
}

/// One watched path and what changing it means.
class DevWatchTarget {
  final String path;

  /// Directories and files need different watchers, and using the wrong one
  /// fails at runtime rather than at construction.
  final bool isDirectory;

  final Set<DevChangeAction> actions;

  /// When set, only files with one of these extensions count.
  final Set<String>? extensions;

  const DevWatchTarget({
    required this.path,
    required this.isDirectory,
    required this.actions,
    this.extensions,
  });

  /// Whether a change at [changed] is one this target acts on.
  bool accepts(String changed) {
    final only = extensions;
    if (only == null) return true;
    final dot = changed.lastIndexOf('.');
    return dot >= 0 && only.contains(changed.substring(dot));
  }
}

/// Everything `dartvel dev` watches, and what each change triggers.
///
/// Paths come from configuration rather than being hardcoded. The previous
/// watcher assumed `lib/pages` and `lib/backend` while the generator honoured
/// `pagesDir` and `backendDir`, so a project that moved either got a watcher
/// pointed at nothing — silently, because a watcher on a missing directory
/// simply never fires.
List<DevWatchTarget> dartvelWatchTargets({
  required String root,
  required String pagesDir,
  required String backendDir,
  required List<String> envFiles,
}) {
  return <DevWatchTarget>[
    // Dart the app runs. Flutter reloads it in place.
    DevWatchTarget(
      path: '$root/$pagesDir',
      isDirectory: true,
      actions: const <DevChangeAction>{
        DevChangeAction.regenerate,
        DevChangeAction.hotReloadFlutter,
      },
    ),
    // Dart the server runs. The generated client changes with it, so the app
    // reloads too or it will be calling signatures that no longer exist.
    DevWatchTarget(
      path: '$root/$backendDir',
      isDirectory: true,
      actions: const <DevChangeAction>{
        DevChangeAction.regenerate,
        DevChangeAction.restartBackend,
        DevChangeAction.hotReloadFlutter,
      },
    ),
    // No Dart changed, so there is nothing for Flutter to reload — but the
    // backend has the old library mapped until it restarts.
    DevWatchTarget(
      path: '$root/packages/dartvel_shelf/rust',
      isDirectory: true,
      actions: const <DevChangeAction>{
        DevChangeAction.rebuildNative,
        DevChangeAction.restartBackend,
      },
    ),
    // A .dv file anywhere in lib: generation writes its .dart file, which
    // Flutter then reloads like any other Dart change.
    DevWatchTarget(
      path: '$root/lib',
      isDirectory: true,
      actions: const <DevChangeAction>{
        DevChangeAction.regenerate,
        DevChangeAction.hotReloadFlutter,
      },
      extensions: const {'.dv'},
    ),
    for (final envFile in envFiles)
      DevWatchTarget(
        path: '$root/$envFile',
        isDirectory: false,
        actions: const <DevChangeAction>{
          DevChangeAction.regenerate,
          DevChangeAction.restartBackend,
          DevChangeAction.hotReloadFlutter,
        },
      ),
  ];
}

/// Whether a filesystem event represents an actual edit.
///
/// Editors save on focus loss, formatters rewrite bytes that are already
/// there, and build tools stamp mtimes. Acting on the event rather than the
/// content restarts a backend for a stray save.
///
/// A null [previousDigest] means nothing has been recorded yet, and skipping
/// then would mean never acting at all.
bool dartvelChangeIsMeaningful({
  required String? previousDigest,
  required String currentDigest,
}) {
  if (previousDigest == null) return true;
  return previousDigest != currentDigest;
}

/// The observability settings the development backend runs with.
///
/// A deployed server keeps /_dartvel/logs and /_dartvel/traces closed unless
/// asked, because a log buffer holds everything a service has seen. On a
/// developer's own machine that default would mean `dartvel logs` and
/// `dartvel traces` answer "not serving that" against the very server
/// `dartvel dev` just started, which reads as two broken commands rather than
/// as a deliberate default.
///
/// [parent] wins wherever it says anything. Somebody who set
/// DARTVEL_DIAGNOSTICS=0 has a reason -- a port that is not as private as it
/// looks, most likely -- and a convenience default that overrode it would be
/// a security bug wearing a helpful face.
Map<String, String> dvDevBackendEnvironment(
  Map<String, String> parent, {
  DVStudioDevGrant? studioDevGrant,
}) =>
    <String, String>{
      // The grant the printed Studio link carries, so a backend restarted on
      // a change goes on honouring the link printed once.
      if (studioDevGrant != null)
        DVStudioDevGrant.environmentVariable: studioDevGrant.token,
      'DARTVEL_DIAGNOSTICS': parent['DARTVEL_DIAGNOSTICS'] ?? '1',
      // Louder than a deployment. Development is where the detail is worth
      // the noise.
      'DARTVEL_LOG_LEVEL': parent['DARTVEL_LOG_LEVEL'] ?? 'debug',
    };


/// The development backend's entry point: the generated backend on the
/// configured port, with Studio at [admin] from [adminRoot] when the project
/// has not turned the admin off, over [sqliteFile] when DATABASE_URL is not
/// set (the project's own SQLite file; null for a server database).
String dvDevServerSource({
  required DVAdminMount admin,
  required String adminRoot,
  String? projectRoot,
  String? sqliteFile,
}) {
  String quoted(String value) =>
      "'${value.replaceAll(r'\', r'\\').replaceAll("'", r"\'").replaceAll(r'$', r'\$')}'";
  final String studio = admin.enabled
      ? '''
    admin: const core.DVAdminMount(path: ${quoted(admin.path)}, enabled: true, requiresAuth: true),
    adminRoot: ${quoted(adminRoot)},
    studioDevGrant: core.DVStudioDevGrant.fromEnvironment(Platform.environment),
${projectRoot == null ? '' : '''    studioSourceRoot: ${quoted(projectRoot)},
    studioStructureRoot: ${quoted(p.join(projectRoot, '.dart_tool', 'dartvel_semantics'))},
'''}'''
      : '';
  return '''
import 'dart:async';
import 'dart:io';
import 'package:dartvel_core/dartvel.dart' as core;
import 'package:dartvel_shelf/dartvel_shelf.dart' as dv;
import 'dartvel_backend.g.dart' as cfg;
import 'dartvel_backend_routes.g.dart' as gen;

Future<void> main() async {
  stdout.writeln('dartvel backend build: ' + (cfg.dvGenBuildId));
  // DV.FileStorage on disk, as a web-server binary keeps it: files in
  // DARTVEL_DATA_DIR, else in the project's .dartvel folder (ignored by
  // git), so the restart that follows every change keeps every upload.
  final String data = (Platform.environment['DARTVEL_DATA_DIR'] ?? '').trim();
  core.dvKeepServerFilesIn(data.isNotEmpty ? data : ${quoted(projectRoot == null ? '.dartvel' : p.join(projectRoot, '.dartvel'))});
  final handle = await gen.startBackend(
    host: '0.0.0.0',
    port: cfg.backendPort,
    cors: const dv.CorsOptions(
      allowAnyOrigin: true,
      allowAnyMethod: true,
      allowAnyHeader: true,
    ),
${sqliteFile == null ? '' : '    defaultDatabase: const core.DVDatabaseConnection(engine: core.DVDatabaseEngine.sqlite, database: ${quoted(sqliteFile)}),\n'}$studio  );
  stdout.writeln('dartvel backend listening on http://' + handle.host + ':' + handle.port.toString() + cfg.apiBasePath);
  await Completer<void>().future;
}
''';
}

/// The `dartvel:` section of the project's pubspec, or null.
Object? _dartvelSection(String root) {
  final File pubspec = File(p.join(root, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return null;
  try {
    final Object? document = loadYaml(pubspec.readAsStringSync());
    final Object? section = document is Map ? document['dartvel'] : null;
    // Platform settings at either home, platforms.<name> or <name>.
    return section is Map ? dvWithPlatforms(section.cast<Object?, Object?>()) : section;
  } on Object {
    return null;
  }
}
