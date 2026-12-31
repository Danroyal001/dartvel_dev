import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show DynamicLibrary;
import 'dart:io';
import 'dart:typed_data';
import 'package:args/command_runner.dart';
import 'package:dartvel_core/binary_payload.dart' show DVAssetEncoding;
import 'package:dartvel_shelf/native_codec.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../build/guarded_capture.dart' show dvGuardedRoutePage, dvPublicCaptureAnswers, dvSignedInCaptureAnswers;
import '../build/app_entry.dart';
import '../build/app_id.dart';
import '../build/brownfield.dart';
import '../build/compiler_diagnostics.dart';
import '../build/display_settings.dart';
import '../build/lazy_backfill_setting.dart';
import '../build/node_runtime_bundle.dart';
import '../build/web_fonts.dart';
import '../analysis/conventions_check.dart';
import '../analysis/syntax_check.dart';
import '../analysis/tooltip_lint.dart';
import '../build/accessibility_audit.dart';
import '../build/studio_data.dart';
import '../build/studio_parts.dart';
import '../build/admin_mount.dart';
import '../build/docs_build.dart';
import '../build/docs_mount.dart';
import '../docs/docs_site.dart';
import '../build/image_variants_build.dart';
import '../build/minify.dart';
import 'package:dartvel_core/dartvel.dart'
    show
        DVAdMobSettings,
        dvSignedInNavigation,
        DVAdsSettings,
        DVDevClientManifest,
        DVWasmEngines,
        dvLegacyPlatformKeys,
        DVHosts,
        DVModuleEnvironment,
        DVHomeWidgetSpec,
        DVAppShortcut,
        DVAppShortcutsConfig,
        DVBuildLifecycle,
        DVImageVariants,
        dvAndroidPermissionNames,
        dvIosPermissions,
        dvIosUsageKeysFor,
        dvOfflineRoute,
        dvSitemapForOrigin,
        DVDocsMount,
        DVFileStorageConfig,
        DVCrashBuildMode,
        DVCrashConfig,
        DVFcmAppConfig,
        DVPushConfig,
        DVWebPushConfig;

import '../build/android_home_widget.dart';
import '../build/android_crash_handler.dart';
import '../build/android_push_bridge.dart';
import '../build/android_abi_filter.dart';
import '../build/symbols_bundle.dart';
import 'symbols_command.dart';
// dvPurchasesDeclared is the same rule in both bridges; the Apple one is used.
import '../build/android_billing_bridge.dart' hide dvPurchasesDeclared;
import '../build/android_calls_bridge.dart';
import '../build/android_home_launcher.dart';
import '../build/android_tv.dart';
import '../build/android_timers.dart';
import '../build/ads_platform.dart';
import '../build/app_shortcuts.dart';
import '../build/document_slots.dart' show DVDocumentSlotsWrite, dvReadDocumentSlots, dvWriteDocumentSlots;
import '../build/android_capture_bridge.dart';
import '../build/android_media_bridge.dart';
import '../build/android_drag_drop_bridge.dart';
import '../build/ios_drag_drop_bridge.dart';
import '../build/file_storage_permissions.dart';
import 'store_command.dart' show dvWriteDataSafetyFiles;
import '../build/scene3d_native.dart';
import '../build/build_target.dart';
import '../build/target_packages.dart';
import '../build/android_context_provider.dart';
import '../build/android_kiosk_manifest.dart';
import '../build/android_release_hardening.dart';
import '../build/apple_home_widget.dart';
import '../build/apple_storekit.dart';
import '../build/apple_widget_reload.dart';
import '../build/apple_widget_target.dart';
import '../build/deep_link_files.dart';
import '../build/ios_deep_links.dart';
import '../build/ios_platform_shim.dart';
import '../build/desktop_entry.dart';
import '../build/elinux_bundle.dart';
import '../build/app_icon.dart';
import '../build/embedded_icons.dart';
import '../build/launcher_identity.dart';
import '../build/platform_scaffold.dart';
import '../build/asset_patch.dart';
import '../build/build_cache.dart';
import '../build/build_changes.dart';
import '../build/file_associations.dart';
import '../config/dartvel_section.dart';
import 'version_command.dart' show dartvelCliVersion;
import '../build/native_splash.dart';
import '../build/capture_completeness.dart';
import '../build/home_widget_check.dart';
import '../build/declaration_check.dart';
import '../doctor/pubspec_overrides_check.dart';
import '../build/module_call_check.dart';
import '../build/device_profile_check.dart';
import '../build/default_app_icon.dart' show dvIsDefaultIcon;
import '../build/pwa_icons.dart';
import '../build/web_branding.dart';
import '../build/pwa_manifest.dart';
import '../secrets/secrets_analysis.dart';
import '../build/pwa_service_worker.dart';
import '../build/renderer_hints.dart';
import '../build/cross_origin_isolation.dart'
    show dvCrossOriginIsolationBlockers;
import '../build/wasm_deferred.dart';
import '../build/build_timings.dart';
import '../build/route_documents.dart';
import '../build/tool_identity.dart';
import '../build/capture_deps.dart';
import '../build/chrome_launch.dart' show dvSystemChrome, dvNewestCachedChrome;
import 'package:puppeteer/puppeteer.dart' as puppeteer show puppeteer;
import '../build/android_gradle_speed.dart';
import '../build/android_biometric_bridge.dart';
import '../build/android_sms_code_bridge.dart';
import '../generators/backend_generator.dart' show dvServerOptions;
import '../build/web_renderer.dart';
import '../build/route_prefetch.dart';
import '../build/sdk_floor.dart';
import '../build/build_lifecycle.dart';
import '../build/favicon_derivative.dart';
import '../build/seo_head.dart';
import '../build/page_text.dart';
import '../build/semantic_html.dart';
import '../build/removed_web_options.dart';
import '../build/guard_probe.dart';
import '../build/semantics_capture.dart';
import '../build/seo_cards.dart'
    show DVSeoCardInputs, dvPlaceSeoCard, dvSeoCardAppCode, dvSeoCardLogo, dvSeoCardPathFor, dvSeoCardPlanPathFor;
import '../build/ssr_first_capture.dart' show dvLayoutCapturePathFor, dvLayoutFonts, dvShellWithSsrFirstTheme;
import '../build/server_config.dart';
import '../build/supervisor_unit.dart';
import '../build/render_backends.dart';
import '../build/static_seo.dart';
import '../build/static_paths_runner.dart';
import '../build/static_generation.dart';
import '../build/server_binary.dart';
import '../build/linux_package_build.dart';
import '../packaging/formats.dart' show dvPackageFormats;
import '../packaging/package_model.dart' show DVLinuxArch;
import '../build/server_assets.dart' show dvPreEncodeAssets, dvRoutesManifestFile, dvPreEncodeWebOutput, dvPreEncodeWorkers, dvSharedAssetEncodings, dvSharedBuildCache, dvTrimSharedBuildCache;
import '../build/server_compile.dart'
    show DVCompiledServer, dvReadCompiledServer, dvServerCompileInputs, dvWriteCompiledServer;
import '../build/web_server.dart';
import '../build/web_server_prefetch.dart';
import '../graph/module_mounts.dart';
import '../graph/project_graph.dart';
import '../utils/build_runner.dart';
import '../generators/client_generator.dart' show ClientGenerator;
import '../utils/logger.dart';
import '../utils/toolchain.dart';
import '../build/build_profile.dart';
import '../cloud/cloud_build.dart';
import '../devclient/android_dev_client.dart';
import '../devclient/apple_dev_client.dart';
import '../devclient/linux_dev_client.dart';
import '../devclient/windows_dev_client.dart';
import '../devclient/dev_client_project.dart';

// Re-exported: DVRenderBackend moved beside the other build helpers so the
// client generator can name it without importing a command, and every caller
// that already reached for it through this library keeps working.
export '../build/render_backends.dart';

typedef BuildPreflight = Future<bool> Function(
  String platform, {
  bool? autoInstall,
});

typedef BuildProcessRun = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  bool runInShell,
});

typedef BuildProcessStart = Future<Process> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Map<String, String>? environment,
  bool runInShell,
});

typedef BuildRunnerDependencyCheck = bool Function(String root);

/// Platforms built with the standard `flutter build` executable.
const flutterBuildPlatforms = <String>[
  'android',
  'ios',
  'web',
  'windows',
  'macos',
  'linux',
  'fireos',
];

/// Embedded/television platforms built through dedicated Flutter embedders:
/// `flutter-tizen` (Samsung), `flutter-elinux` (Sony), `flutter-webos` (LG)
/// and `flutter-tvos` (community, Apple TV).
///
/// tvOS lives here and not in [flutterBuildPlatforms]: Apple ships no tvOS
/// Flutter embedder, and `flutter build ios` produces an iPhone app whatever
/// the caller names it.
const embeddedBuildPlatforms = <String>[
  'tizen',
  'sony-elinux',
  'webos',
  'tvos',
];

/// Web output served by a Dartvel server rather than written to files.
///
/// The same pages from the same pieces, decided per request instead of at
/// build time -- which is the only way a model-backed page or a parameterised
/// route can be served correctly, because neither can be written to a file
/// ahead of being asked for.
const webServerBuildPlatforms = <String>[
  'web-server',
];

/// The free set built by `--platform all`. Distribution-image formats
/// (`sony-elinux-iso`/`sony-elinux-img`) are intentionally excluded; they are
/// explicit packaging targets, not part of a general build. Targets a package
/// registered (see [DVBuildTarget]) are added to it when the package is
/// installed.
const allBuildPlatforms = <String>[
  ...flutterBuildPlatforms,
  ...embeddedBuildPlatforms,
];

/// Every free target `dartvel build <platform>` accepts, positionally or via
/// `--platform`. Includes the distribution-image and alias target names, which
/// [normalizeBuildTarget] resolves to a base platform.
const buildPlatformArguments = <String>[
  ...allBuildPlatforms,
  // Not in allBuildPlatforms: `--platform all` should not produce both a
  // static web build and a server one, since they are two answers to the
  // same question and the second would overwrite the first.
  ...webServerBuildPlatforms,
  'tpk',
  'sony-elinux-iso',
  'sony-elinux-img',
  'all',
];

/// Every name `dartvel build` accepts: the free targets, the paid ones (which
/// it refuses with [dvTargetRefusal] unless a package provides them) and any
/// a package registered in this process.
List<String> buildTargetArguments() => <String>[
      ...buildPlatformArguments,
      for (final String name in <String>{
        ...dvPaidTargets.keys,
        ...DVBuildTargets.names,
      })
        if (!buildPlatformArguments.contains(name)) name,
    ];

/// Whether `pubspec.yaml` opts this application into terminal rendering.
///
/// `dartvel.terminal: true`, and nothing else. An application that says
/// nothing gets no terminal backend, which is the rule the whole feature rests
/// on: a rendering backend costs binary size for every user who never reaches
/// it.
///
/// A value that is neither boolean is refused rather than guessed. `yes`, `1`
/// and a nested map are all plausible things to write and all ambiguous;
/// guessing one way links a backend nobody asked for, and guessing the other
/// silently ignores a request that was made.
bool readTerminalOptIn(YamlMap? pubspec) =>
    dvTerminalOptInFrom(pubspec?['dartvel']);

/// The same answer, from the `dartvel:` section rather than the whole pubspec.
///
/// Split out because the generator holds that section and had grown its own
/// reading of the key -- `dv['terminal'] == true`, which answers false for
/// `yes`, `"true"` and `1`. Those are values a person writes meaning yes and
/// YAML does not make booleans, so a project that asked for a terminal got a
/// main declaring a GUI surface. One function, one verdict.
bool dvTerminalOptInFrom(Object? dartvel) {
  if (dartvel is! YamlMap) return false;
  if (!dartvel.containsKey('terminal')) return false;

  final value = dartvel['terminal'];
  if (value is bool) return value;
  throw FormatException(
    'dartvel.terminal must be true or false, not "$value". Terminal '
    'rendering is linked into a build or it is not; there is no third state.',
  );
}

/// The backends a build links, from the target's format and the application's
/// opt-in.
///
/// The whole rule, and both halves of it are exclusions:
///
/// | build | gui | terminal |
/// |---|---|---|
/// | plain desktop | yes | no |
/// | desktop + `dartvel.terminal: true` | yes | yes |
/// | a terminal-only target (`format: tui`) | no | yes |
///
/// A terminal build contains no GUI backend at all — not a window that stays
/// closed. A plain desktop build contains no terminal code. Nothing gives an
/// application a backend it did not ask for.
Set<DVRenderBackend> resolveRenderBackends({
  required String? format,
  required bool terminalOptIn,
}) {
  // Asking for a terminal build is the stronger statement: the pubspec key
  // enables a mode, it does not add one back.
  if (format == 'tui') return const <DVRenderBackend>{DVRenderBackend.terminal};
  return terminalOptIn
      ? const <DVRenderBackend>{DVRenderBackend.gui, DVRenderBackend.terminal}
      : const <DVRenderBackend>{DVRenderBackend.gui};
}

/// Resolves which platform to build from the positional argument and the
/// `--platform` option.
///
/// The documented surface is positional (`dartvel build web`,
/// `dartvel build tizen`), so a positional argument wins. `--platform` remains
/// supported, and giving both is an error rather than a silent preference —
/// picking one would build something the user did not ask for.
///
/// Throws [FormatException] on an unknown or ambiguous request.
String resolveRequestedPlatform({
  required List<String> positional,
  required String optionValue,
  required bool optionWasParsed,
}) {
  if (positional.length > 1) {
    throw FormatException(
      'Expected at most one platform, got: ${positional.join(', ')}. '
      'Build one platform at a time, or use "all".',
    );
  }

  if (positional.isEmpty) return optionValue;

  final requested = positional.first;
  if (!buildTargetArguments().contains(requested)) {
    throw FormatException(
      '"$requested" is not a known build platform. '
      'Allowed: ${buildPlatformArguments.join(', ')}.',
    );
  }

  if (optionWasParsed && optionValue != requested) {
    throw FormatException(
      'Conflicting platforms: "$requested" and --platform=$optionValue. '
      'Pass only one.',
    );
  }

  return requested;
}

/// Whether [platform] can be built from a [hostOs] (a `Platform.operatingSystem`
/// value such as `linux`, `macos`, or `windows`).
///
/// Flutter has no cross-compilation for desktop targets: a Windows desktop
/// build needs Windows and Visual Studio, a Linux desktop build needs Linux
/// with clang and GTK, and the Apple targets need macOS. Claiming otherwise
/// does not enable a build — it turns an unbuildable target into a hard
/// failure instead of a clean skip.
///
/// Web is host-independent. Android and its `fireos` variant are treated as
/// available everywhere because they depend on the Android SDK rather than the
/// host OS; a missing SDK surfaces as Flutter's own diagnostic. A target a
/// package registered answers for itself.
bool isPlatformAvailableOn(String platform, String hostOs) {
  final DVBuildTarget? packaged = DVBuildTargets.lookup(platform);
  if (packaged != null) return packaged.availableOn(hostOs);
  switch (platform) {
    case 'web':
    case 'web-server':
    case 'android':
    case 'fireos':
      return true;
    case 'ios':
    case 'macos':
    case 'tvos':
      return hostOs == 'macos';
    case 'windows':
      return hostOs == 'windows';
    case 'linux':
      return hostOs == 'linux';
    default:
      return false;
  }
}

class BuildCommand extends Command<void> {
  /// Where this build's time goes, printed when it ends
  /// (build/dartvel_build_timings.json).
  final DVBuildTimings _timings = DVBuildTimings();

  /// The timings table, once the build has finished or failed.
  void _reportTimings() {
    final List<String> table = _timings.table();
    if (table.isEmpty) return;
    Logger.log('');
    Logger.log('⏱  Build timings (build/dartvel_build_timings.json):');
    for (final String line in table) {
      Logger.log('   $line');
    }
    _timings.write(_projectRoot);
  }

  @override
  final String name = 'build';

  @override
  String get description =>
      'Build for production. Pass a platform (dartvel build web) or omit it to '
      'build every available platform.';

  @override
  String get invocation => 'dartvel build [platform]';

  BuildCommand({
    BuildPreflight? preflight,
    BuildProcessRun? processRun,
    this._processStart,
    BuildRunnerDependencyCheck? hasBuildRunner,
    bool Function(String)? onPath,
    this._cloud,
    // The project; null reads the working directory when the command runs.
    // A test passes its own, because that directory is one value shared by
    // every suite in the process.
    this._root,
  })  : _preflightOverride = preflight,
        _onPathOverride = onPath,
        _processRun = processRun ?? _defaultProcessRun,
        _hasBuildRunner = hasBuildRunner ?? hasBuildRunnerDependency {
    argParser
      ..addOption('platform',
          abbr: 'p',
          allowed: buildTargetArguments(),
          defaultsTo: 'all',
          help: 'Target platform (or pass it positionally)')
      ..addOption('profile',
          allowed: DVBuildProfile.names,
          defaultsTo: DVBuildProfile.release.name,
          allowedHelp: const <String, String>{
            'development': 'Flutter debug (JIT). On Android, iOS, macOS, Linux and '
                'Windows it '
                'carries the dev-client pairing, so `dartvel dev` can hot '
                'reload it over the network.',
            'profile': 'Flutter profile mode.',
            'release': 'Flutter release mode.',
          },
          help: 'What kind of build to make.')
      ..addOption('target', abbr: 't', help: 'Target entry point')
      ..addOption('format',
          allowed: <String>['bundle', 'iso', 'img', 'aab', 'ipa', for (final f in dvPackageFormats) f.name],
          allowedHelp: <String, String>{
            for (final f in dvPackageFormats) f.name: 'Linux (dartvel build linux or web-server): ',
            'bundle': 'Sony eLinux: a bundle directory.',
            'iso': 'Sony eLinux: a bootable ISO image.',
            'img': 'Sony eLinux: a disk image.',
            'aab': 'Android: an App Bundle, which Google Play takes.',
            'ipa': 'iOS: an IPA, which App Store Connect takes. Signed with the '
                'signing Xcode is configured with, or --export-options-plist.',
          },
          help: 'The package a target is built as.')
      ..addFlag('codesign',
          defaultsTo: null,
          help: 'With --format ipa: sign the IPA. --no-codesign builds the '
              'unsigned archive (build/ios/archive) instead.')
      ..addOption('export-options-plist',
          help: 'With --format ipa: the ExportOptions.plist naming the export '
              'method, team and provisioning profile to sign with.')
      ..addOption('device-profile',
          help: 'Named embedded device profile from pubspec.yaml')
      ..addFlag('simulator',
          defaultsTo: false,
          negatable: false,
          help: 'Build for a simulator rather than a device (iOS, tvOS). '
              'On tvOS device builds are AOT and need a configured Xcode '
              'signing team, so this is the only unsigned path.')
      ..addOption('build-timeout',
          help: 'Minutes before a stalled build is killed (0 disables). '
              'A build that stops producing output is the failure mode worth '
              'guarding: it looks identical to a slow one and costs far more.')
      ..addOption('arch',
          allowed: ['arm', 'arm64', 'x64'],
          defaultsTo: 'arm64',
          help: 'Target architecture: for embedded builds, and on an Android build the one ABI to build (all three without it)')
      ..addFlag('split-per-abi',
          defaultsTo: false, help: 'Split APKs per ABI (Android)')
      ..addFlag('brownfield',
          negatable: false,
          help: "Build what an existing native app embeds, through Flutter's "
              'add-to-app: an AAR on android, XCFrameworks on ios and macos. '
              'Written to build/brownfield/<target> with a HOST.md.')
      ..addFlag('cache',
          defaultsTo: true,
          help: 'Reuse a step whose inputs are byte-for-byte unchanged '
              '(the Flutter web build, each route\'s semantics capture, the '
              'web-server backend compile). '
              'Kept in ~/.dartvel/cache/builds/<app>, shared by every checkout of the app (DARTVEL_BUILD_CACHE moves it); --no-cache builds everything afresh.')
      ..addOption('build-number', help: 'Build number')
      ..addOption('build-name', help: 'Build name/version')
      ..addFlag('obfuscate',
          defaultsTo: true, help: 'Obfuscate code (release only)')
      ..addFlag('upload-symbols',
          defaultsTo: false,
          help: 'After an Android release build, send its mapping and debug '
              'symbols to the crash backend (dartvel.crashes.symbols.url). '
              'The token is read from DARTVEL_SYMBOLS_TOKEN. Also on with '
              'dartvel.crashes.symbols.upload: true; `dartvel symbols upload` '
              'does it separately.')
      ..addFlag('tree-shake-icons', defaultsTo: true, help: 'Tree shake icons')
      ..addFlag('prerender',
          defaultsTo: true,
          help: 'Read the semantics tree of each page into the HTML a '
              'crawler sees. --no-prerender skips it, and every page then '
              'ships with an empty body to anything that does not run '
              'scripts. For a build nobody serves: a screenshot, a smoke '
              'test, a local run.')
      ..addOption('capture-jobs',
          help: 'How many pages the semantics read keeps open at once. '
              'Defaults to three quarters of the cores, at most eight, and '
              'no more than fit in the memory the build may use.')
      ..addFlag('capture-in-app',
          defaultsTo: true,
          help: 'Boot the app once in each page of the semantics read and '
              'move it between routes, rather than loading every route '
              'afresh. A route that redirects is still loaded afresh.')
      ..addFlag('minify',
          defaultsTo: true,
          help: 'Take the whitespace and the comments out of the HTML, CSS '
              'and JavaScript the build writes. Nobody downloads the '
              'indentation. --no-minify leaves it in, for a build somebody '
              'is about to read.')
      ..addFlag('auto-install',
          defaultsTo: null,
          help: 'Install missing build tools without prompting. Defaults to '
              'prompting when interactive, and to installing in CI. Use '
              '--no-auto-install to require a pre-provisioned toolchain.')
      ..addFlag('cloud',
          defaultsTo: false,
          negatable: false,
          help: 'Build on Dartvel Cloud instead of this machine, which needs '
              'no SDK for the target: iOS and macOS build on a macOS worker. '
              'Prints the build log as it runs and downloads the artifacts '
              'into build/cloud/<target>. Needs a paid Dartvel Cloud plan.')
      ..addFlag('strict',
          defaultsTo: false,
          help: 'Treat convention warnings (DV-CONV-xxx) as errors.')
      ..addOption('cloud-os',
          allowed: const <String>['linux', 'macos', 'windows'],
          help: 'With --cloud and web-server: the operating system of the '
              'worker, which is the one the server executable runs on. '
              'Defaults to linux.')
      ..addOption('cloud-token',
          help: 'The Dartvel Cloud token for --cloud. Defaults to '
              'DARTVEL_CLOUD_TOKEN, which keeps it out of shell history.');
  }

  final String? _root;
  final DVCloudBuilder? _cloud;

  /// The profile of the build being run, set once `run` has parsed it.
  DVBuildProfile _profile = DVBuildProfile.release;

  /// The options of the build being run, for a packaged target.
  DVBuildOptions _options = const DVBuildOptions(
    buildMode: '--release',
    profile: 'release',
  );

  /// The project being built, read once per use rather than cached, so a
  /// command constructed before the CLI knows its directory still builds the
  /// directory it is run in.
  String get _projectRoot => _root ?? Directory.current.path;

  final BuildPreflight? _preflightOverride;
  final bool Function(String)? _onPathOverride;

  /// Overridable so a test never depends on what is installed on the machine
  /// running it — the mistake that let a Fuchsia test assert an executable
  /// name for weeks while nothing by that name was ever present.
  bool _isOnPath(String executable) =>
      (_onPathOverride ?? isExecutableOnPath)(executable);
  final BuildProcessRun _processRun;
  final BuildProcessStart? _processStart;
  final BuildRunnerDependencyCheck _hasBuildRunner;

  static Future<ProcessResult> _defaultProcessRun(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    bool runInShell = false,
  }) {
    return Process.run(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      runInShell: runInShell,
    );
  }

  @override
  Future<void> run() async {
    final root = _projectRoot;

    final String rawPlatform;
    try {
      rawPlatform = resolveRequestedPlatform(
        positional: argResults?.rest ?? const <String>[],
        optionValue: argResults?['platform'] as String,
        optionWasParsed: argResults?.wasParsed('platform') ?? false,
      );
    } on FormatException catch (error) {
      Logger.log('❌ ${error.message}');
      exit(64); // EX_USAGE
    }

    final String? packageFormat = argResults?['format'] as String?;
    final bool? codesignFlag = argResults?['codesign'] as bool?;
    final String? exportOptionsPlist = argResults?['export-options-plist'] as String?;
    final bool cloudRequested = argResults?['cloud'] == true;

    // A target this CLI does not build itself. Registered in this process, it
    // is built below like any other; otherwise a package in the project's
    // dependencies provides it and the build is run through that package's
    // executable; otherwise it is refused, saying how to get it. Dartvel
    // Cloud builds paid targets for a paid account, so --cloud goes on to the
    // cloud whatever is installed here.
    final DVBuildTarget? packagedTarget = DVBuildTargets.lookup(rawPlatform);
    if (packagedTarget == null &&
        dvIsPackageTarget(rawPlatform) &&
        !cloudRequested) {
      final DVTargetPackage? provider = dvTargetPackageFor(root, rawPlatform);
      if (provider != null && !dvIsDelegatedRun()) {
        exitCode = await dvDelegateToTargetPackage(
          provider,
          <String>['build', ...?argResults?.arguments],
          projectRoot: root,
        );
        return;
      }
      if (provider != null) {
        Logger.log('❌ ${provider.name} declares $rawPlatform in its '
            '$dvTargetManifestFile but did not register it.');
      } else {
        Logger.log('❌ ${dvTargetRefusal(rawPlatform)}');
      }
      exitCode = 69; // EX_UNAVAILABLE
      return;
    }

    final String? packageProblem = packagedTarget?.packageFormatProblem(
          format: packageFormat,
          simulator: argResults?['simulator'] as bool? ?? false,
        ) ??
        dvPackageFormatProblem(
          platform: normalizeBuildTarget(rawPlatform).platform,
          format: packageFormat,
          simulator: argResults?['simulator'] as bool? ?? false,
          codesign: codesignFlag,
          exportOptionsPlist: exportOptionsPlist,
        );
    if (packageProblem != null) {
      Logger.log('❌ $packageProblem');
      exitCode = 64; // EX_USAGE
      return;
    }
    final String? linuxPackageProblem = dvLinuxPackageProblem(
      platform: normalizeBuildTarget(rawPlatform).platform,
      format: packageFormat,
      requestedArch: (argResults?.wasParsed('arch') ?? false) ? argResults!['arch'] as String : null,
      profile: argResults?['profile'] as String,
      host: DVLinuxArch.host,
    );
    if (linuxPackageProblem != null) {
      Logger.log('❌ $linuxPackageProblem');
      exitCode = 64; // EX_USAGE
      return;
    }

    // --brownfield: refused before anything is generated when the target has
    // no brownfield build or this machine cannot make it, since a build that
    // cannot finish is never started.
    final bool brownfield = argResults?['brownfield'] == true;
    if (brownfield && !cloudRequested) {
      final String? problem = dvBrownfieldPreflight(
          root: root, platform: normalizeBuildTarget(rawPlatform).platform);
      if (problem != null) {
        Logger.log('❌ $problem');
        exitCode = 69; // EX_UNAVAILABLE
        return;
      }
    }

    if (cloudRequested) {
      final String cloudTarget = dvPaidTargetAliases[rawPlatform] ??
          normalizeBuildTarget(rawPlatform).platform;
      if (cloudTarget == 'all') {
        Logger.log('❌ Name the target to build in the cloud, for example '
            'dartvel build ios --cloud.');
        exitCode = 64; // EX_USAGE
        return;
      }
      exitCode = await (_cloud ?? DVCloudBuilder()).run(DVCloudBuildRequest(
        root: root,
        target: cloudTarget,
        profile: argResults?['profile'] as String,
        token: argResults?['cloud-token'] as String?,
        format: packageFormat == 'aab' || packageFormat == 'ipa' ? packageFormat : null,
        codesign: codesignFlag ?? true,
        simulator: argResults?['simulator'] as bool? ?? false,
        os: argResults?['cloud-os'] as String?,
      ));
      return;
    }

    final buildProfile = DVBuildProfile.parse(argResults?['profile'] as String);
    final isRelease = buildProfile == DVBuildProfile.release;
    _profile = buildProfile;
    final String? requestedTarget = argResults?['target'] as String?;
    final formatFlag = argResults?['format'] as String?;
    final deviceProfile = argResults?['device-profile'] as String?;
    final simulator = argResults?['simulator'] as bool? ?? false;
    final arch = argResults?['arch'] as String;
    final archExplicit = argResults?.wasParsed('arch') ?? false;
    final splitPerAbi = argResults?['split-per-abi'] as bool;
    final buildNumber = argResults?['build-number'] as String?;
    final buildName = argResults?['build-name'] as String?;
    final obfuscate = argResults?['obfuscate'] as bool;
    final treeShakeIcons = argResults?['tree-shake-icons'] as bool;
    final autoInstall = argResults?['auto-install'] as bool?;
    final buildTimeout =
        parseBuildTimeout(argResults?['build-timeout'] as String?);

    // A distribution-target name (`sony-elinux-iso`) resolves to a base
    // platform plus a format; an explicit `--format` overrides the default.
    final normalized = normalizeBuildTarget(rawPlatform);
    final platforms = normalized.platform == 'all'
        ? <String>[
            ...allBuildPlatforms,
            for (final DVBuildTarget packaged in DVBuildTargets.all)
              if (packaged.buildsWithAll) packaged.name,
          ]
        : [normalized.platform];
    final format = formatFlag ?? normalized.format;
    _options = DVBuildOptions(
      buildMode: buildProfile.flutterFlag,
      profile: buildProfile.name,
      entryPoint: requestedTarget,
      simulator: simulator,
      arch: arch,
      archExplicit: archExplicit,
      format: format,
      buildNumber: buildNumber,
      buildName: buildName,
      obfuscate: obfuscate && isRelease,
      treeShakeIcons: treeShakeIcons,
      splitPerAbi: splitPerAbi,
      deviceProfile: deviceProfile,
      timeout: buildTimeout,
      codesign: codesignFlag ?? true,
      exportOptionsPlist: exportOptionsPlist,
      autoInstall: autoInstall,
    );

    // Resolved once, before any target runs, so a mistyped opt-in is reported
    // before minutes of generation rather than after.
    final Set<DVRenderBackend> renderBackends;
    try {
      renderBackends = packagedTarget?.renderBackends ??
          resolveRenderBackends(
            format: format,
            terminalOptIn: readTerminalOptIn(readPubspecYaml(root)),
          );
    } on FormatException catch (error) {
      Logger.log('❌ ${error.message}');
      exit(78); // EX_CONFIG
    }
    // dartvel.fileStorage decides manifest permissions, Info.plist keys and
    // entitlements on several platforms. A mistake in it is a mistake on
    // every one of them, so it stops the build before any is written.
    final List<String> fileStorageProblems =
        DVFileStorageConfig.parse(_dartvelSection(root)['fileStorage']).problems;
    if (fileStorageProblems.isNotEmpty) {
      for (final String problem in fileStorageProblems) {
        Logger.log('❌ $problem');
      }
      exit(78); // EX_CONFIG
    }
    // dartvel.scene3d.enabled generates a call into dartvel_scene. Without the
    // package that is a compile error naming a file the developer never wrote.
    final String? scene3dProblem = dvScene3dDependencyProblem(readPubspecYaml(root));
    if (scene3dProblem != null) {
      Logger.log('❌ $scene3dProblem');
      exit(78); // EX_CONFIG
    }

    // What the project declares, before anything is generated. Never start a
    // build that cannot finish reads as being about tools -- the host, the
    // SDK, the embedder -- and a declaration the build cannot honour is the
    // same thing one layer up. Both were checked by `dartvel doctor` alone,
    // so a pipeline that runs a build and not a doctor shipped them.
    // And whether the device being built for can run what is being built.
    // The specification names device-profile compatibility among the things
    // a build validates before it starts; the decision existed in the module
    // manifest verifier and no caller ever passed it a target, so an image
    // built happily around a module that cannot run on it.
    final DVDeviceProfileCheck profileCheck =
        DVDeviceProfileCheck.run(root, profile: deviceProfile);
    if (!profileCheck.ok) {
      Logger.log('❌ DV-ELINUX-004: the selected device profile cannot run '
          'this application:');
      for (final String line in profileCheck.lines) {
        Logger.log(line);
      }
      exit(78); // EX_CONFIG
    }

    // pub reads the overrides in pubspec_overrides.yaml in place of the
    // pubspec's and says nothing about the ones it dropped, which then show
    // up as a compile error minutes into the build. Said before anything is
    // resolved; the build goes on, since leaving one out can be deliberate.
    final DVPubspecOverridesCheck overridesCheck =
        DVPubspecOverridesCheck.run(root);
    for (final String line in overridesCheck.lines) {
      Logger.log('⚠ $line');
    }

    final DVDeclarationCheck declarations = DVDeclarationCheck.run(root);
    if (!declarations.ok) {
      Logger.log('❌ The project declares something this build cannot honour:');
      for (final String line in declarations.lines) {
        Logger.log(line);
      }
      Logger.log('   Run `dartvel doctor` for the whole picture.');
      exit(78); // EX_CONFIG
    }

    // Whether the project's own sources parse, before anything reads them.
    // The checks below and the generators read source text, and a file that
    // does not parse otherwise surfaces minutes later inside the compiler,
    // or as generated code that does not compile.
    final DVSyntaxReport syntax = await dvCheckProjectSyntax(
      root,
      helper: await dvSyntaxHelperOfThisCli(),
    );
    for (final String note in syntax.notes) {
      Logger.log('⚠ $note');
    }
    if (syntax.findings.isNotEmpty) {
      final List<String> lines = dvSyntaxReportLines(syntax);
      Logger.log('❌ ${lines.first} Nothing was generated or built.');
      lines.skip(1).forEach(Logger.log);
      exit(65); // EX_DATAERR
    }

    // Everything hoverable has a tooltip, and it is the control's name.
    // Mandatory in every Dartvel app: a debug build refuses a nameless icon
    // control at run time, and this is the same rule read from the source so a
    // release build cannot ship one either.
    final List<DVTooltipFinding> untooltipped = dvScanProjectForTooltips(root);
    if (untooltipped.isNotEmpty) {
      Logger.log('❌ ${untooltipped.length} control(s) have no tooltip. '
          'Everything hoverable has a tooltip, and the same words are its '
          'screen-reader name:');
      for (final DVTooltipFinding finding in untooltipped) {
        Logger.log('   $finding');
      }
      exit(78); // EX_CONFIG
    }

    // Convention checks: reported as warnings, or errors with --strict.
    final bool strict = argResults?['strict'] == true;
    final List<DVConventionFinding> conventionFindings =
        dvScanProjectForConventions(root);
    if (conventionFindings.isNotEmpty) {
      if (strict) {
        Logger.log('❌ ${conventionFindings.length} convention finding(s) '
            '(DV-CONV-xxx):');
        for (final f in conventionFindings) {
          Logger.log('   $f');
        }
        exit(78); // EX_CONFIG
      } else {
        Logger.log('⚠ ${conventionFindings.length} convention warning(s) '
            '(DV-CONV-xxx); use --strict to treat as errors:');
        for (final f in conventionFindings) {
          Logger.log('   $f');
        }
      }
    }

    // A call the build can see reaching a module operation declared
    // unavailable, or declaring nothing, where this build runs.
    final DVModuleCallCheck moduleCalls =
        DVModuleCallCheck.run(root, platforms: platforms.toSet(), <DVModuleEnvironment>{
      for (final String platform in platforms)
        (DVBuildTargets.lookup(platform)?.basePlatform ?? platform) == 'web'
            ? DVModuleEnvironment.web
            : (platform == 'server' || platform == 'backend')
                ? DVModuleEnvironment.backend
                : DVModuleEnvironment.native,
    });
    if (!moduleCalls.ok) {
      Logger.log('❌ This build calls a module where it cannot run:');
      for (final String line in moduleCalls.lines) {
        Logger.log(line);
      }
      exit(78); // EX_CONFIG
    }

    // Reported from here on. DV.lifecycle.build had a setter nothing
    // called, so every observer saw idle for the whole pipeline and could not
    // tell a build that was generating from one that had failed from one that
    // never started.
    final DVBuildStages stages = DVBuildStages();
    Logger.log('🔨 Building Dartvel project...');
    if (renderBackends.contains(DVRenderBackend.terminal)) {
      Logger.log(
        renderBackends.contains(DVRenderBackend.gui)
            ? '   Rendering: GUI and terminal.'
            : '   Rendering: terminal only.',
      );
    }
    Logger.log('');

    var skipped = 0;
    final buildablePlatforms = <String>[];
    final preflight = _preflightOverride ?? _preflight;
    // Android release builds refused for want of a release key, before any
    // generation: a build that cannot be signed correctly cannot finish.
    var refused = 0;
    for (final platform in platforms) {
      if (await preflight(platform, autoInstall: autoInstall)) {
        // A packaged target built from the Android project needs the same
        // release key. A brownfield AAR does not: it is a library the host
        // app links, and the host signs the app with its own key.
        final String? keyProblem = isRelease && !brownfield
            ? _androidReleaseKeyProblem(
                root, DVBuildTargets.lookup(platform)?.basePlatform ?? platform)
            : null;
        if (keyProblem != null) {
          Logger.log('❌ $keyProblem');
          refused += 1;
          continue;
        }
        // dartvel.web.renderer misspelt, or wasm where it cannot be used.
        final String? rendererProblem = _webRendererProblem(
            root, DVBuildTargets.lookup(platform)?.basePlatform ?? platform);
        if (rendererProblem != null) {
          Logger.log('❌ $rendererProblem');
          refused += 1;
          continue;
        }
        // A placeholder application id (com.example), or none: stores
        // refuse it, and an app shipped under it can never move.
        final String? idProblem = brownfield
            ? null
            : dvAppIdRefusal(
            root,
            normalizeBuildTarget(
                    DVBuildTargets.lookup(platform)?.basePlatform ?? platform)
                .platform);
        if (idProblem != null) {
          Logger.log('❌ $idProblem');
          refused += 1;
          continue;
        }
        buildablePlatforms.add(platform);
      } else {
        skipped += 1;
      }
    }

    if (buildablePlatforms.isEmpty) {
      if (refused > 0) {
        stages.failed();
        Logger.log('');
        Logger.log('❌ Build completed with $refused failed target(s) and '
            '$skipped skipped target(s).');
        exitCode = 1;
        return;
      }
      Logger.log('');
      Logger.log('✅ Build complete with $skipped skipped target(s).');
      return;
    }

    // Generate Dartvel routes/client/backend artifacts before optional user
    // build_runner builders so they can consume the generated client barrel.
    _checkSecrets(root);

    Logger.log('📝 Generating Dartvel artifacts...');
    final routesResult = await _timings.time('generate (dartvel routes)', () => stages.run(
      DVBuildLifecycle.generating,
      () => _processRun(
        'dart',
        [
          'run',
          'dartvel_cli:dartvel',
          'routes',
          // Generation runs in its own process and cannot see the -cli/-tui
          // suffix that was typed here. Without being told, it re-derived the
          // linked backends from dartvel.terminal alone -- a different
          // question with a different answer -- and a terminal-only build
          // generated a main that declared a GUI it does not contain.
          '--render',
          renderBackendsFlag(renderBackends),
        ],
        workingDirectory: root,
        runInShell: true,
      ),
    ));

    if (routesResult.exitCode != 0) {
      // Reported before the exit, because a process that leaves on a non-zero
      // code without saying so leaves the signal on `generating` for whatever
      // reads it next.
      stages.failed();
      for (final String line in generationFailureDetail(routesResult)) {
        Logger.log(line);
      }
      Logger.log('❌ Dartvel artifact generation failed');
      exit(1);
    }

    if (_hasBuildRunner(root)) {
      Logger.log('📦 Running build_runner...');
      final buildRunnerResult = await _timings.time('build_runner', () => stages.run(
        DVBuildLifecycle.generating,
        () => _processRun(
          'dart',
          ['run', 'build_runner', 'build', '--delete-conflicting-outputs'],
          workingDirectory: root,
          runInShell: true,
        ),
      ));

      if (buildRunnerResult.exitCode != 0) {
        Logger.log('⚠️  build_runner failed');
      }
    } else {
      Logger.log(
        '📦 No build_runner dependency declared; nothing further to generate.',
      );
    }

    // The entry Flutter compiles: the one asked for, else the generated
    // lib/dartvel_client/main.g.dart, which keeps the process's arguments
    // for DV.run() and calls the app's own main. Read after generation,
    // which writes it.
    final String? target = dvBuildEntryTarget(requestedTarget, root);
    final buildMode = buildProfile.flutterFlag;

    if (brownfield) {
      for (final String target in buildablePlatforms) {
        final int code = await dvRunBrownfieldBuild(
          root: root,
          platform: target,
          buildMode: buildMode,
          log: Logger.log,
          run: (String executable, List<String> arguments, String directory) async =>
              (await _processRun(executable, arguments,
                      workingDirectory: directory, runInShell: true))
                  .exitCode,
        );
        if (code != 0) {
          exitCode = code;
          return;
        }
      }
      return;
    }

    var failures = refused;
    for (final p in buildablePlatforms) {
      // What this target can do with the home widgets the application
      // declares. Per target rather than once, because a single command
      // builds several and the answer differs: an Android build carries
      // them and a web build cannot.
      final DVHomeWidgetCheck homeWidgets =
          DVHomeWidgetCheck.run(root, target: p);
      if (!homeWidgets.ok) {
        Logger.log('❌ The project declares home widgets this build cannot '
            'carry:');
      }
      for (final String line in homeWidgets.lines) {
        Logger.log(line);
      }
      if (!homeWidgets.ok) exit(78); // EX_CONFIG

      // A target a package registered builds itself, with the pipeline's
      // own pieces handed to it.
      final DVBuildTarget? packaged = DVBuildTargets.lookup(p);
      if (packaged != null) {
        switch (await packaged.build(_TargetContext(this, root))) {
          case DVBuildTargetResult.succeeded:
            break;
          case DVBuildTargetResult.skipped:
            skipped += 1;
          case DVBuildTargetResult.failed:
            failures += 1;
        }
        continue;
      }

      if (p == 'sony-elinux') {
        final result = await _buildELinuxBundle(
          root: root,
          arch: resolveEmbeddedArch(p, arch,
              explicit: archExplicit, host: _hostArchitecture()),
          isRelease: isRelease,
          buildMode: buildMode,
          timeout: buildTimeout,
          target: target,
        );
        switch (result) {
          case DVBuildTargetResult.succeeded:
            break;
          case DVBuildTargetResult.skipped:
            skipped += 1;
          case DVBuildTargetResult.failed:
            failures += 1;
        }
        continue;
      }

      final result = embeddedBuildPlatforms.contains(p)
          ? await _buildEmbedded(
              p,
              buildMode,
              timeout: buildTimeout,
              format: p == 'sony-elinux' ? (format ?? 'bundle') : null,
              deviceProfile: deviceProfile,
              simulator: simulator,
              arch: resolveEmbeddedArch(p, arch, explicit: archExplicit),
              target: target,
            )
          : await _buildPlatform(
              p,
              buildMode,
              timeout: buildTimeout,
              target: target,
              splitPerAbi: splitPerAbi,
              buildNumber: buildNumber,
              buildName: buildName,
              obfuscate: obfuscate && isRelease,
              treeShakeIcons: treeShakeIcons,
              deviceProfile: deviceProfile,
              simulator: simulator,
              format: format,
              codesign: codesignFlag ?? true,
              exportOptionsPlist: exportOptionsPlist,
            );
      switch (result) {
        case DVBuildTargetResult.succeeded:
          break;
        case DVBuildTargetResult.skipped:
          skipped += 1;
        case DVBuildTargetResult.failed:
          failures += 1;
      }
    }

    _reportTimings();
    Logger.log('');
    if (failures > 0) {
      stages.failed();
      Logger.log(
        '❌ Build completed with $failures failed target(s) and $skipped skipped target(s).',
      );
      exitCode = 1;
      return;
    }
    if (skipped > 0) {
      // Skipped is not failed: the targets that ran, ran. A build that skipped
      // an unavailable toolchain and produced everything else is complete.
      stages.completed();
      Logger.log('✅ Build complete with $skipped skipped target(s).');
      return;
    }
    stages.completed();
    Logger.log('✅ Build complete!');
  }

  Future<DVBuildTargetResult> _buildPlatform(
    String platform,
    String buildMode, {
    String? target,
    bool splitPerAbi = false,
    String? buildNumber,
    String? buildName,
    bool obfuscate = false,
    bool treeShakeIcons = false,
    bool simulator = false,
    Duration? timeout,
    String? deviceProfile,
    String? format,
    bool codesign = true,
    String? exportOptionsPlist,
    DVPlatformVariant? variant,
  }) async {
    final _VariantRun run = _VariantRun();
    try {
      return await _buildPlatformSteps(
        platform,
        buildMode,
        target: target,
        splitPerAbi: splitPerAbi,
        buildNumber: buildNumber,
        buildName: buildName,
        obfuscate: obfuscate,
        treeShakeIcons: treeShakeIcons,
        simulator: simulator,
        timeout: timeout,
        deviceProfile: deviceProfile,
        format: format,
        codesign: codesign,
        exportOptionsPlist: exportOptionsPlist,
        variant: variant,
        run: run,
      );
    } finally {
      // A variant that prepared the project is told the build ended, however
      // it ended, so whatever it wrote can come back out.
      final finish = variant?.finish;
      if (finish != null && run.prepared && !run.finished) {
        await finish(_TargetContext(this, _projectRoot), built: false);
      }
    }
  }

  Future<DVBuildTargetResult> _buildPlatformSteps(
    String platform,
    String buildMode, {
    String? target,
    bool splitPerAbi = false,
    String? buildNumber,
    String? buildName,
    bool obfuscate = false,
    bool treeShakeIcons = false,
    bool simulator = false,
    Duration? timeout,
    String? deviceProfile,
    String? format,
    bool codesign = true,
    String? exportOptionsPlist,
    DVPlatformVariant? variant,
    required _VariantRun run,
  }) async {
    // What the build reports itself as: the platform, or the target a package
    // registered riding on its pipeline.
    final String label = variant?.name ?? platform;
    Logger.log('');
    Logger.log('🔨 Building for $label...');
    final String project = platform;
    // Before anything is generated: a release build with no release key is
    // one that cannot finish correctly, and the debug key is not a fallback.
    final bool androidFamily =
        const <String>{'android', 'fireos'}.contains(platform);
    DVAndroidReleaseConfig? androidRelease;
    _androidSigningEnvironment = null;
    if (androidFamily) {
      try {
        androidRelease =
            DVAndroidReleaseConfig.parse(_dartvelSection(_projectRoot));
      } on FormatException catch (error) {
        Logger.log('❌ ${error.message}');
        return DVBuildTargetResult.failed;
      }
      if (buildMode == '--release') {
        final DVAndroidSigningResolution signing = dvResolveAndroidSigning(
          root: _projectRoot,
          config: androidRelease,
          environment: Platform.environment,
        );
        if (signing.signing == null) {
          Logger.log('❌ ${signing.problem}');
          return DVBuildTargetResult.failed;
        }
        _androidSigningEnvironment = signing.signing!.environment;
        Logger.log('   Release key: ${signing.signing!.keyAlias} from '
            '${signing.signing!.source}.');
      }
    }
    // dartvel.web.wasm. A value it cannot read was refused before
    // generation; checked again here for a target reached some other way.
    final String? rendererProblem = _webRendererProblem(_projectRoot, platform);
    if (rendererProblem != null) {
      Logger.log('❌ $rendererProblem');
      return DVBuildTargetResult.failed;
    }
    final bool webWasm = _webWasm(_projectRoot, platform);
    if (webWasm) {
      Logger.log('   WebAssembly: skwasm on Chromium browsers with WasmGC, '
          'Safari 26.2+ and Firefox 147+, CanvasKit and dart2js elsewhere '
          '(dartvel.web.wasm: false to turn it off, {safari: false} or '
          '{firefox: false} to leave one on dart2js).');
      if (platform == 'web-server') {
        if (dvServerOptions(_projectRoot).crossOriginIsolated) {
          Logger.log('   Cross-origin isolated (COOP same-origin, COEP '
              'credentialless): skwasm draws on a worker thread.');
        } else {
          final List<String> blockers =
              dvCrossOriginIsolationBlockers(_projectRoot);
          Logger.log(blockers.isEmpty
              ? '   Not cross-origin isolated (dartvel.web.crossOriginIsolated: '
                  'false): skwasm draws on the main thread.'
              : '   Not cross-origin isolated, so skwasm draws on the main '
                  'thread: ${blockers.join(' ')} Set '
                  'dartvel.web.crossOriginIsolated: true if none of that '
                  'needs it.');
        }
      }
    }
    final bool scaffoldOk = await dvEnsurePlatformScaffold(
      root: _projectRoot,
      platform: project,
      processRun: _processRun,
    );
    if (!scaffoldOk) return DVBuildTargetResult.failed;
    _applyAppId(project);
    // dartvel.deepLinks, before anything is built for a target it names
    // nothing for (DV-LINKS-001): a link file with no application in it is a
    // link that opens the browser, from a build that succeeded.
    final DVDeepLinkConfig? deepLinks;
    try {
      deepLinks = DVDeepLinkConfig.parse(_dartvelSection(_projectRoot)['deepLinks']);
    } on FormatException catch (error) {
      Logger.log('❌ ${error.message}');
      return DVBuildTargetResult.failed;
    }
    final List<String> linkErrors = deepLinks?.missingIdentifiers(<String>{
          project == 'fireos' ? 'android' : project,
        }) ??
        const <String>[];
    if (linkErrors.isNotEmpty) {
      for (final String error in linkErrors) {
        Logger.log('❌ $error');
      }
      return DVBuildTargetResult.failed;
    }
    // Before Xcode packages the bundle: the document and URL types live in
    // its Info.plist.
    if (platform == 'macos') _writeMacosDesktopEntries(_projectRoot);
    // Before Xcode reads the project: an extension target cannot be added to
    // a build that has already started, and a widget with no target is Swift
    // that nothing compiles.
    if (project == 'ios' || project == 'macos') {
      _writeAppleHomeWidgets(_projectRoot, project);
      // The StoreKit 2 bridge DV.Purchases reaches over the Objective-C
      // runtime, for a project that declares dartvel.purchases. Before Xcode
      // reads the project, like the widget shim it sits beside.
      if (dvWriteAppleStoreKit(
          _projectRoot, project, _dartvelSection(_projectRoot))) {
        Logger.log('   Purchases: StoreKit 2 bridge compiled into $project/Runner.');
      }
    }
    if (project == 'ios' || project == 'macos') {
      // Before Xcode reads Info.plist and the entitlements: what
      // dartvel.fileStorage lets the app reach outside its own container.
      if (!_writeAppleFileStorage(_projectRoot, project)) return DVBuildTargetResult.failed;
    }
    if (project == 'ios') _writeIosDeepLinks(_projectRoot);
    if (project == 'ios') _writeIosFileAssociations(_projectRoot);
    // After the deep links: the quick-action handler stores its route where
    // that capture does, and both are blocks in the same delegate.
    if (project == 'ios') _writeIosAppShortcuts(_projectRoot);
    if (project == 'ios') _writeAdMob(_projectRoot, 'ios');
    // Before Xcode reads the project: the Swift the iOS DV.Platform
    // bindings call, and the usage descriptions iOS terminates an app
    // without.
    if (project == 'ios') _writeIosPlatformShim(_projectRoot);
    if (project == 'ios') _writeIosDragDrop(_projectRoot);
    if (project == 'ios') _writeIosAssociatedDomains(_projectRoot, deepLinks);
    // Before Gradle reads the manifest: a lock-task launcher is two things
    // in it, and neither can be added at run time.
    if (platform == 'android' || platform == 'fireos') {
      // Before the kiosk block, so a manifest that gets both keeps them in
      // a stable order and the diff stays readable.
      _writeAndroidContextProvider(_projectRoot, buildMode);
      // After the Context provider and before the kiosk, because it adds to
      // the same manifest and the order the blocks appear in is the order
      // they are written.
      _writeAndroidCaptureBridge(_projectRoot);
      _writeAndroidMedia(_projectRoot);
      _writeAndroidSmsCode(_projectRoot);
      _writeAndroidBiometrics(_projectRoot);
      // A target riding on this pipeline may leave a step out; what an
      // earlier build wrote for it then comes back out of the shared project.
      final Map<DVPlatformStep, String> leftOut =
          variant?.leaveOut ?? const <DVPlatformStep, String>{};
      final String? noKiosk = leftOut[DVPlatformStep.kiosk];
      if (noKiosk != null) {
        _stripAndroidKiosk(_projectRoot, label, noKiosk);
      } else {
        _writeAndroidKioskFiles(_projectRoot);
      }
      _writeAndroidFileAssociations(_projectRoot);
      final String? noWidgets = leftOut[DVPlatformStep.homeWidgets];
      if (noWidgets != null) {
        _stripAndroidHomeWidgets(_projectRoot, label, noWidgets);
      } else {
        _writeAndroidHomeWidgets(_projectRoot);
      }
      _writeAndroidAppShortcuts(_projectRoot);
      _writeAdMob(_projectRoot, 'android');
      _writeAndroidHomeLauncher(_projectRoot);
      // After the home launcher: with both on, it decides what is already there.
      _writeAndroidTv(_projectRoot);
      _writeAndroidTimers(_projectRoot);
      _writeAndroidDeepLinks(_projectRoot, deepLinks);
      // Before Gradle resolves dependencies: the billing library is one.
      final String? noPurchases = leftOut[DVPlatformStep.purchases];
      if (noPurchases != null) {
        if (dvPurchasesDeclared(_dartvelSection(_projectRoot))) {
          Logger.log('[i] dartvel.purchases is not in the $label build: '
              '$noPurchases');
        }
        _writeAndroidBilling(_projectRoot, include: false);
      } else {
        _writeAndroidBilling(_projectRoot);
      }
      // And WebRTC, for dartvel.calls. After the media and capture blocks, so
      // a permission either of them declares is not declared twice.
      _writeAndroidCalls(_projectRoot);
      // And so is Firebase Cloud Messaging, for dartvel.push.android. Only a
      // Google Play build: FCM needs Play services, which Fire OS does not have
      // and a target riding on this pipeline may leave out.
      final String? noPush = leftOut[DVPlatformStep.push];
      _writeAndroidPush(_projectRoot,
          enabled: platform == 'android' && noPush == null,
          reason: noPush);
      // Gradle writes native debug symbols only when asked.
      _writeAndroidSymbolsRequest(_projectRoot);
      // Every plugin's native libraries for the --arch ABI alone: Flutter builds
      // libflutter.so and libapp.so for that one, and an APK that also claims
      // another ABI crashes on a phone that picks it.
      dvWriteAndroidAbi(_projectRoot,
          arch: _options.archExplicit ? _options.arch : null);
      // Gradle's build cache and parallel execution, before Gradle starts.
      dvWriteAndroidGradleSpeed(_projectRoot);
    }
    // After every other manifest writer, so the INTERNET line and the
    // <application> attributes are decided on the manifest that ships.
    if (androidRelease != null) _writeAndroidRelease(_projectRoot, androidRelease);
    // A development build pairs with `dartvel dev`: the tunnel,
    // the activity a scanned link opens, and the entrypoint that starts it.
    if (_profile.isDevelopment &&
        dvDevClientPlatforms.contains(platform) &&
        !(variant?.leaveOut.containsKey(DVPlatformStep.devClient) ?? false)) {
      final bool written = switch (platform) {
        'ios' || 'macos' => _writeAppleDevClient(_projectRoot, platform, target),
        'linux' => _writeLinuxDevClient(_projectRoot, target),
        'windows' => _writeWindowsDevClient(_projectRoot, target),
        _ => _writeAndroidDevClient(_projectRoot, target),
      };
      if (!written) return DVBuildTargetResult.failed;
    } else if (project == 'ios' || project == 'macos') {
      // A profile or release build of a project that was built for
      // development: the tunnel and the development Info.plist come back out
      // of the Xcode project, so nothing of them can reach this build.
      _stripAppleDevClient(_projectRoot, project);
    } else if (platform == 'linux') {
      _stripLinuxDevClient(_projectRoot);
    } else if (platform == 'windows') {
      _stripWindowsDevClient(_projectRoot);
    }
    // Flutter GPU, which a dartvel.scene3d project renders through, is off
    // by default on every native platform and switched on in its own file.
    _writeScene3dGpu(_projectRoot, project);
    // Before the platform build reads them: the launch theme, the launch
    // storyboard and the runner's first colour are each read once, at the
    // start, and a splash written after that ships in the next build.
    if (const <String>{'android', 'fireos', 'ios', 'macos', 'linux'}
        .contains(project)) {
      _writeNativeSplash(_projectRoot, project);
    }
    // The launcher's name and icon, from dartvel.pwa, for the same reason.
    {
      final List<String> launcher = dvWriteLauncherIdentity(_projectRoot, project);
      if (launcher.isNotEmpty) {
        Logger.log('🏷️  Launcher name and icon from dartvel.pwa: '
            '${launcher.length} file(s) written.');
      }
    }

    final args = <String>[
      ...resolveFlutterBuildArguments(
        platform: platform,
        // A development web-server build (dartvel deploy --dev) compiles the
        // JavaScript app at dart2js's release setting: Flutter's debug mode
        // (-O1, asserts, unminified) measured slower, 186 and 229 s against
        // 133 s on a dartvel create app (docs/build-performance.md).
        buildMode: platform == 'web-server' && _profile.isDevelopment ? '--release' : buildMode,
        // A target that leaves the dev client out keeps its own entrypoint.
        target: (variant?.leaveOut.containsKey(DVPlatformStep.devClient) ??
                false)
            ? target
            : dvDevelopmentBuildTarget(
                platform: platform,
                profile: _profile,
                target: target,
              ),
        splitPerAbi: splitPerAbi,
        buildNumber: buildNumber,
        buildName: buildName,
        obfuscate: obfuscate,
        treeShakeIcons: treeShakeIcons,
        deviceProfile: deviceProfile,
        simulator: simulator,
        format: format,
        codesign: codesign,
        exportOptionsPlist: exportOptionsPlist,
        // Before the build, because the app is handed the list as a
        // compile-time value: which images have variants, and how wide each is.
        imageVariants: _imageVariants(_projectRoot, platform),
        // Studio's routes, compiled into the application where this build's
        // server will guard them.
        studio: platform == 'web-server' && _servesStudio(_projectRoot) != null,
        wasm: webWasm,
        deprecatedJsInterop: _webDeprecatedJsInterop(_projectRoot),
        // Only when --arch was typed: its default is for embedded builds.
        androidArch: androidFamily && _options.archExplicit ? _options.arch : null,
      ),
      ...?variant?.flutterArguments,
      // dartvel.display: how big the app is drawn on a television, a signage
      // panel or a watch. A value the app would not understand fails here.
      ...dvDisplayDefines(_dartvelSection(_projectRoot)),
      // dartvel.web.lazyBackfill: build what lazy lists hold back while the
      // page is idle (off by default).
      ...dvLazyBackfillDefines(_dartvelSection(_projectRoot)),
    ];

    // Check if platform is available
    if (!await _isPlatformAvailable(platform)) {
      Logger.log(
          '⚠️  Platform $platform not available on this system. Skipping...');
      return DVBuildTargetResult.skipped;
    }

    // The target riding on this pipeline, once Dartvel's own writers have
    // prepared the project and before Flutter reads it.
    final prepare = variant?.prepare;
    if (prepare != null || variant?.finish != null) run.prepared = true;
    if (prepare != null &&
        !await prepare(_TargetContext(this, _projectRoot))) {
      Logger.log('❌ $label build failed');
      return DVBuildTargetResult.failed;
    }

    // Before the build copies web/index.html into the output, so the built
    // page carries it whether or not it also goes through the SEO pass. A
    // page without one is laid out by a phone at a notional 980 CSS pixels
    // and scaled down, which makes every breakpoint report "desktop" on a
    // phone.
    if (platform == 'web' || platform == 'web-server') {
      if (dvEnsureProjectViewport(_projectRoot)) {
        Logger.log('   Added a viewport meta to web/index.html.');
      }
    }

    // dartvel.platforms.web.document checked before anything compiles: a
    // snippet that would break every page fails the build here, not after
    // minutes of compiling.
    if (platform == 'web' || platform == 'web-server') {
      final List<String> slotProblems = <String>[];
      dvReadDocumentSlots(_projectRoot, _dartvelSection(_projectRoot), slotProblems);
      if (slotProblems.isNotEmpty) {
        Logger.error('The HTML in dartvel.platforms.web.document would break the page:');
        for (final String problem in slotProblems) {
          stderr.writeln('   $problem');
        }
        Logger.log('❌ $platform build failed');
        return DVBuildTargetResult.failed;
      }
    }

    // When this build began: the symbols it writes are newer than this, and
    // the ones an earlier build left in the same directories are not.
    final DateTime buildStartedAt = DateTime.now();

    // Printed before starting, so a log that ends here says exactly what was
    // invoked. A macOS build once stopped at this point and produced nothing
    // for 41 minutes; the log could not even show the command.
    // The backend compile needs none of the web output: it runs beside
    // Flutter's build instead of after everything else.
    // The last build's routes manifest, before anything replaces build/web:
    // which routes this build changes is reported against it.
    if (platform == 'web-server') {
      _previousRoutes = dvRouteDocumentHashes(File(p.join(_projectRoot, 'build', 'web', dvRoutesManifestFile)));
    }
    if (platform == 'web-server') _startServerCompile(_projectRoot);
    final cache = _buildCache;
    final webOutput = Directory(p.join(_projectRoot, 'build', 'web'));
    final DVContentHash? webInputs =
        (platform == 'web' || platform == 'web-server') && cache.enabled
        ? dvWebBuildInputs(
            projectRoot: _projectRoot,
            flutterArguments: args,
            platform: platform,
            profile: buildMode,
            dartvelVersion: dartvelCliVersion,
            flutterVersion: await _flutterVersion(),
          )
        : null;
    final String? webKey = webInputs?.digest;
    // What changed since the last build's web compile, by input: said on
    // the console, kept in build/dartvel_build_changes.json, and what an
    // asset-only edit is recognised by.
    final DVStageInputs stageInputs = DVStageInputs.of(_projectRoot);
    final List<String>? webChanged =
        webInputs == null ? null : stageInputs.changedSince('flutter-web', webInputs.inputs);
    int? exitCode;
    final Stopwatch compileClock = Stopwatch()..start();
    if (webKey != null && cache.restore('flutter-web', webKey, webOutput)) {
      Logger.log('   ${dvStageSummary('Flutter web build', reused: true, changed: webChanged)} Reused its output.');
      exitCode = 0;
      _timings.add('flutter build $platform', compileClock.elapsed, detail: 'inputs unchanged, reused');
      _stageReports['flutter-web'] = DVStageReport(reused: true, changed: webChanged);
    } else if (webKey != null &&
        webChanged != null &&
        stageInputs.lastKey('flutter-web') != null &&
        _patchAssetsOnly(cache, stageInputs, webOutput, webChanged)) {
      // Only the contents of declared assets changed: the last output with
      // those files written over is what Flutter would write.
      Logger.log('   Flutter web build: only assets changed (${webChanged.join(', ')}); '
          'kept the compiled app and wrote the new files over.');
      exitCode = 0;
      _timings.add('flutter build $platform', compileClock.elapsed, detail: 'assets only, compile kept');
      _stageReports['flutter-web'] = DVStageReport(reused: true, changed: webChanged);
      cache.store('flutter-web', webKey, webOutput);
    } else {
      if (webInputs != null) {
        Logger.log('   ${dvStageSummary('Flutter web build', reused: false, changed: webChanged)}');
        _stageReports['flutter-web'] = DVStageReport(reused: false, changed: webChanged);
      }
      // From an empty directory: Flutter writes into build/web without
      // clearing it, so what an earlier build's later steps left there
      // (routes, prefetch manifest, pages) would otherwise be stored as
      // Flutter's output and decide the capture keys. A restored entry
      // replaces the directory the same way, so cached and uncached builds
      // start the later steps from the same files.
      if ((platform == 'web' || platform == 'web-server') &&
          webOutput.existsSync()) {
        webOutput.deleteSync(recursive: true);
      }
      Logger.log('   flutter ${args.join(' ')}');

      // A wasm build runs verbose, quietly: the whole log, every command
      // Flutter ran among it, goes to build/flutter_web_build.log, and only
      // Flutter's own progress lines and the compiler's errors reach the
      // console.
      final bool quietLog = webWasm &&
          (platform == 'web' || platform == 'web-server');
      // A JavaScript-only build: Flutter otherwise runs a dart2wasm dry run
      // beside dart2js to warn about wasm incompatibilities, a compiler front
      // end's worth of work whose only output is those warnings.
      final List<String> noDryRun = !webWasm &&
              (platform == 'web' || platform == 'web-server')
          ? const <String>['--no-wasm-dry-run']
          : const <String>[];
      final StringBuffer verboseLog = StringBuffer();
      Future<List<void>>? streamsDone;
      final Map<String, String>? signingEnvironment =
          _androidSigningEnvironment;
      final proc = await (_processStart ?? Process.start)(
        'flutter',
        // -v straight after `build web`, leaving every argument as it was.
        quietLog
            ? <String>[...args.take(2), '-v', ...args.skip(2)]
            : <String>[...args, ...noDryRun],
        workingDirectory: _projectRoot,
        runInShell: true,
        // The release key reaches Gradle through the environment only: never
        // through the command line, which the log above prints and `ps` shows.
        environment: signingEnvironment == null
            ? _buildEnvironment
            : <String, String>{
                ...(_buildEnvironment ?? Platform.environment),
                ...signingEnvironment,
              },
      );

      if (quietLog) {
        void keep(String line) {
          verboseLog.writeln(line);
          final String shown = dvWithoutLogStamp(line);
          // The compiler's own errors too (`lib/x.dart:3:5: Error: ...`),
          // which start with the file rather than with a word.
          if (RegExp(r'^(Compiling |✓ |Font asset|Expected to find|'
                      r'Error|error|Warning|warning|Target )')
                  .hasMatch(shown) ||
              dvIsCompilerError(shown)) {
            stdout.writeln(shown);
          }
        }

        // Read to the end before the log is used: the process can exit with
        // its last lines -- the compiler's error among them -- still in the
        // pipe.
        streamsDone = Future.wait(<Future<void>>[
          proc.stdout
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .listen(keep)
              .asFuture<void>(),
          proc.stderr
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .listen(keep)
              .asFuture<void>(),
        ]);
      } else {
        proc.stdout.listen((data) => stdout.add(data));
        proc.stderr.listen((data) => stderr.add(data));
      }

      exitCode = await _awaitBuild(
        proc,
        timeout: timeout,
        description: 'flutter build $platform',
      );
      if (exitCode == null) return DVBuildTargetResult.failed;
      await streamsDone?.timeout(const Duration(seconds: 30),
          onTimeout: () => <void>[]);

      if (quietLog) {
        final File logFile =
            File(p.join(_projectRoot, 'build', 'flutter_web_build.log'));
        logFile.parent.createSync(recursive: true);
        logFile.writeAsStringSync(verboseLog.toString());
        if (exitCode != 0) {
          final List<String> lines = const LineSplitter()
              .convert(verboseLog.toString());
          for (final String line
              in lines.skip(lines.length > 80 ? lines.length - 80 : 0)) {
            stderr.writeln(line);
          }
          Logger.log('   The whole Flutter log: ${logFile.path}');
          // Last, where it is read first: what the compiler said, file, line
          // and message. The tail above is the Flutter tool's own stack
          // trace, and "ProcessException ... exit code 254" was all a failed
          // build used to show.
          final List<String> compilerErrors =
              dvCompilerErrors(verboseLog.toString());
          if (compilerErrors.isNotEmpty) {
            stderr.writeln('');
            Logger.error('The app does not compile:');
            for (final String line in compilerErrors) {
              stderr.writeln('   $line');
            }
          }
        }
      }

      _timings.add('flutter build $platform', compileClock.elapsed);
      if (quietLog) {
        final Map<String, Duration> targets =
            dvFlutterTargetTimes(verboseLog.toString());
        for (final String name in const <String>['dart2js', 'dart2wasm']) {
          final Duration? elapsed = targets[name];
          if (elapsed != null) {
            _timings.add(name, elapsed, beside: true, depth: 1);
          }
        }
      }
      if (exitCode == 0 && webKey != null)
        cache.store('flutter-web', webKey, webOutput);
    }
    if (exitCode == 0 && webInputs != null) stageInputs.save('flutter-web', webInputs.inputs, key: webKey);

    if (exitCode == 0) {
      if (androidFamily && buildMode == '--release') {
        // The mapping and debug symbols this build wrote are what a crash
        // from it can be read with, and the next build overwrites them.
        if (!await _collectAndroidSymbols(_projectRoot, buildStartedAt)) {
          Logger.log('❌ $platform build failed');
          return DVBuildTargetResult.failed;
        }
      }
      if (platform == 'web' || platform == 'web-server') {
        final root = _projectRoot;
        // Before anything reads the bootstrap: the loader options Dartvel
        // adds -- the wasm allow list (Safari 26.2+, Firefox 147+ unless
        // dartvel.web.wasm says otherwise) and a deferred-module loader that
        // fetches each module once -- which the splash, the renderer hints
        // and the route preloads then decide by.
        _writeLoaderConfig(root, platform);
        // First, before anything reads build/web or lists its parts: Studio's
        // code comes out of the web root, whose every file is public, and a
        // static build is checked to carry none of it.
        if (!_timings.timeSync('separate Studio code', () => _separateStudioCode(root, platform))) {
          Logger.log('❌ $platform build failed');
          return DVBuildTargetResult.failed;
        }
        // Before the capture loads a page: the variants DVImageView asks for
        // have to be there, or the capture records a 404 for every image.
        await _timings.time('image variants', () => _writeStaticImageVariants(root, platform));
        for (final String warning
            in dvRemovedWebOptionWarnings(_dartvelSection(root))) {
          Logger.log('   ⚠ $warning');
        }
        // Before the capture too: the capture lays the page out with the
        // fonts the page will download.
        await _timings.time('fonts (WOFF2, subsetting)', () => _optimizeWebFonts(root));
        // Before anything reads it. The crawler-visible HTML on every page
        // comes from these trees, and a build that skipped the capture would
        // publish whatever the last one produced -- including for a route
        // that has since stopped rendering.
        // The readable /sitemap page reads sitemap.xml, so it has to exist
        // when the capture loads that page.
        await _timings.time('sitemap', () => _writeSitemapBeforeCapture(root));
        // Flutter's output is final now (Studio's code is out, the image
        // variants and fonts are written): encoded beside the semantics read.
        if (platform == 'web-server') _preEncodeWebOutput(root);
        await _captureSemantics(root, server: platform == 'web-server');
        final Stopwatch documentClock = Stopwatch()..start();
        await _writePwaManifest(root);
        _writeSeoHead(root);
        // Into index.html before the route pages are made from it, so every
        // prerendered page opens on the splash rather than on a blank page.
        _writeWebSplash(root);
        // Also into index.html first, for the same reason: every page,
        // served or prerendered, starts fetching the renderer while it parses.
        _writeRendererHints(root);
        // Before the versioning: every page made from it asks for this
        // build's code.
        _versionIndexHtml(root);
        // Last of the writes into index.html: the project's own HTML at the
        // page's edges (dartvel.platforms.web.document), after the capture so
        // an analytics tag never counts the build, and after everything else
        // Dartvel writes so the body edges really are the edges.
        if (!_writeDocumentSlots(root)) {
          Logger.log('❌ $platform build failed');
          return DVBuildTargetResult.failed;
        }
        _timings.add('PWA, SEO, splash, hints, versioning, document slots', documentClock.elapsed);
        if (platform == 'web-server') {
          await _timings.time('routes manifest (SSR documents)', () => _writeWebServerManifest(root));
          // The manifest (every route's document, most of a hot rebuild's
          // new bytes) and the pages rewritten since, beside Studio, the
          // docs, the minify pass and the service worker list.
          _preEncodeWebOutput(root);
          final ({bool ok, DVAdminMount? admin}) dashboard =
              await _timings.time('Studio pages', () => _writeAdminDashboard(root));
          if (!dashboard.ok) {
            Logger.log('❌ $platform build failed');
            return DVBuildTargetResult.failed;
          }
          final DVAdminMount? admin = dashboard.admin;
          // The documentation site, when pubspec asks for one: compiled
          // beside Studio and carried the way Studio is, outside the files
          // the binary serves to anybody.
          final ({bool ok, DVDocsMount? docs}) documentation =
              await _timings.time('docs site', () => _writeDocsSite(root, server: true, admin: admin));
          if (!documentation.ok) {
            Logger.log('❌ $platform build failed');
            return DVBuildTargetResult.failed;
          }
          // Before the executable packs build/web into itself: what is not
          // minified by now ships inside the binary as it was written.
          _timings.timeSync('minify', () => _minifyWebOutput(root));
          _timings.timeSync('service worker asset list', () => _writeServiceWorkerAssets(root));
          // The backend that serves all of it, as one executable file.
          if (await _timings.time('backend compile wait + pack into one binary', () => _buildServerBinary(root,
                  admin: admin, docs: documentation.docs)) ==
              DVBuildTargetResult.failed) {
            Logger.log('❌ $platform build failed');
            return DVBuildTargetResult.failed;
          }
          _reportBuildChanges(root);
        } else {
          // dartvel.hosts needs a server to read the Host header; a static
          // host serves one set of files on every name.
          final String? hostsWarning =
              dvStaticHostsWarning(_dartvelSection(root));
          if (hostsWarning != null) Logger.log('⚠️  $hostsWarning');
          await _timings.time('static pages', () => _writeStaticPages(root));
          // The documentation site, when pubspec asks for a public one: files
          // at its mount like every other page of a static site.
          final ({bool ok, DVDocsMount? docs}) documentation =
              await _writeDocsSite(root, server: false, admin: null);
          if (!documentation.ok) {
            Logger.log('❌ $platform build failed');
            return DVBuildTargetResult.failed;
          }
          // After the per-route pages, so the pass takes the indentation out
          // of every one of them rather than only out of the shell.
          _minifyWebOutput(root);
        }
        // The App Links and Universal Links documents, served from the site
        // the links point at, whichever way the site is served.
        _writeDeepLinkDocuments(root, deepLinks);
        // A static build's files are final here; a web-server build listed
        // its own before the binary packed them.
        if (platform == 'web') _writeServiceWorkerAssets(root);
        // Last, after everything above has written into it: a host serves
        // the upload with the modes it carries, and a directory others cannot
        // enter turns every asset under it into index.html.
        dvMakeWebOutputServable(Directory(p.join(root, 'build', 'web')));
      }
      if (platform == 'linux') _writeLinuxDesktopFiles(_projectRoot);
      if (platform == 'windows') _writeWindowsDesktopFiles(_projectRoot);
      if (!_bundleNodeRuntime(_projectRoot, platform)) {
        Logger.log('❌ $platform build failed');
        return DVBuildTargetResult.failed;
      }
      final finish = variant?.finish;
      if (finish != null) {
        run.finished = true;
        if (!await finish(_TargetContext(this, _projectRoot), built: true)) {
          Logger.log('❌ $label build failed');
          return DVBuildTargetResult.failed;
        }
      }
      if (platform == 'android' && format == 'aab') {
        _writeDataSafetyBesideBundle(_projectRoot, buildMode);
      }
      if (dvIsLinuxPackageFormat(format) && (platform == 'linux' || platform == 'web-server')) {
        final DVLinuxPackageResult packaged = dvBuildLinuxPackage(
          root: _projectRoot,
          platform: platform,
          format: format!,
          arch: DVLinuxArch.host,
          buildName: _options.buildName,
        );
        if (packaged.path == null) {
          Logger.log('❌ $label packaging ($format) failed: ${packaged.problem}');
          return DVBuildTargetResult.failed;
        }
        Logger.log('   Packaged: ${packaged.path}');
      }
      Logger.log('✅ $label build successful');
      return DVBuildTargetResult.succeeded;
    } else {
      Logger.log('❌ $label build failed');
      return DVBuildTargetResult.failed;
    }
  }

  /// The backend compile started beside Flutter's build, and whether it was
  /// compiled with Studio.
  ({bool studio, Future<DVCompiledServer> compiled})? _earlyServer;

  /// Each slow stage's line in build/dartvel_build_changes.json: kept or
  /// run, and which of its inputs changed since the last build.
  final Map<String, DVStageReport> _stageReports = <String, DVStageReport>{};

  /// The routes manifest's hashes from the build before this one, read
  /// before anything replaces build/web.
  Map<String, String>? _previousRoutes;

  /// Writes build/dartvel_build_changes.json and says which routes' server
  /// documents differ from the last build's: the routes a deploy's
  /// before-and-after check needs to look at.
  void _reportBuildChanges(String root) {
    final Map<String, String>? now =
        dvRouteDocumentHashes(File(p.join(root, 'build', 'web', dvRoutesManifestFile)));
    final DVRouteChanges? routes = now == null
        ? null
        : dvChangedRoutes(_previousRoutes, now, serverChanged: _stageReports['server-compile']?.reused == false);
    if (routes != null) {
      Logger.log(routes.all
          ? "   Routes: every route's server document is to be checked (${routes.changed.length})."
          : routes.changed.isEmpty
              ? "   Routes: no route's server document changed (${routes.unchanged} the same)."
              : '   Routes: ${routes.changed.length} server document(s) changed (${routes.changed.take(8).join(', ')}'
                  '${routes.changed.length > 8 ? ', ...' : ''}); ${routes.unchanged} the same.');
    }
    dvWriteBuildChanges(File(p.join(root, 'build', dvBuildChangesFile)), stages: _stageReports, routes: routes, profile: _profile.name);
  }

  /// Restores the last web compile and writes the changed assets over it,
  /// when the inputs that changed are only the contents of declared assets
  /// (asset_patch.dart). False, with build/web to be rebuilt, otherwise.
  bool _patchAssetsOnly(DVBuildCache cache, DVStageInputs stageInputs, Directory webOutput, List<String> changed) {
    final String? lastKey = stageInputs.lastKey('flutter-web');
    final Map<String, String>? previous = stageInputs.lastInputs('flutter-web');
    if (lastKey == null || previous == null || changed.isEmpty) return false;
    // Decided before restoring anything: only asset files may have changed.
    if (!dvChangedAssetsOnly(projectRoot: _projectRoot, changed: changed)) return false;
    if (!cache.restore('flutter-web', lastKey, webOutput)) return false;
    return dvPatchChangedAssets(projectRoot: _projectRoot, output: webOutput, changed: changed, previous: previous);
  }

  /// The encoding cache the binary's pack reads, and the encoding of
  /// Flutter's engine files into it begun beside Flutter's build.
  Directory? _assetEncodings;
  Future<int>? _preEncoding;

  /// How the pack will encode the web files (set beside Flutter's build when
  /// the shared encoding cache is used), and the encodings of this build's
  /// own web output begun ahead of the pack ([_preEncodeWebOutput]).
  ({DVAssetCompression compression, String codecLibrary})? _webEncoding;
  final List<Future<void>> _webPreEncodings = <Future<void>>[];
  Duration _webPreEncodingTime = Duration.zero;
  int _webPreEncoded = 0;

  /// Encodes what build/web holds now into the cache the pack reads, beside
  /// whatever the build does next: the pack then finds those files done
  /// instead of encoding them after everything else. On [dvPreEncodeWorkers]
  /// isolates, so the semantics read it runs beside keeps the cores it is
  /// sized to. Content-keyed: a file rewritten later is encoded again by the
  /// pack, never served stale.
  void _preEncodeWebOutput(String root) {
    final ({DVAssetCompression compression, String codecLibrary})? settings = _webEncoding;
    final Directory? cache = _assetEncodings;
    if (settings == null || cache == null) return;
    final Stopwatch clock = Stopwatch()..start();
    _webPreEncodings.add(dvPreEncodeWebOutput(
      webRoot: p.join(root, 'build', 'web'),
      cache: cache,
      compression: settings.compression,
      codecLibrary: settings.codecLibrary,
      workers: dvPreEncodeWorkers,
    ).then((int encoded) {
      _webPreEncoded += encoded;
      _webPreEncodingTime += clock.elapsed;
    }, onError: (Object error) {
      // The pack encodes whatever is not in the cache.
      Logger.log('   ⚠ Encoding the web output ahead failed ($error); the pack encodes it.');
    }));
  }

  Map<String, String> _serverDefines({required bool studio}) =>
      <String, String>{'dartvel.studio': studio ? 'true' : 'false'};

  Future<ProcessResult> _serverRun(String executable, List<String> arguments,
          {String? workingDirectory}) =>
      _processRun(executable, arguments,
          workingDirectory: workingDirectory, runInShell: true);

  /// Starts the web-server build's backend compile, to run beside Flutter's.
  ///
  /// It reads the generated backend and the application's Dart and none of
  /// the web output, so nothing it needs is still to be written; it was the
  /// last step of the build, three minutes on a cold sample build, run after
  /// everything else had finished.
  void _startServerCompile(String root) {
    final host = dvHostServerLibrary();
    final DVServerLibraryLookup lookup =
        dvLocateServerLibrary(root, subdir: host.subdir, name: host.name);
    if (lookup.file == null) return;
    final bool studio = _servesStudio(root) != null;
    final Future<DVCompiledServer> compiled =
        _compileServer(root, lookup.file!, studio: studio);
    // Flutter's engine files (canvaskit, skwasm) are most of the web output
    // and the same bytes in every project on this Flutter: encoded now, from
    // Flutter's own copy, into the cache the binary's pack reads, while
    // Flutter compiles. Shared by every project on the machine.
    final Directory? shared = _buildCache.enabled ? dvSharedAssetEncodings() : null;
    final String? flutterRoot = dvFlutterRootSync();
    final DVAssetCompression compression =
        _packCompression(root);
    if (shared != null && flutterRoot != null && compression != DVAssetCompression.none) {
      _assetEncodings = shared;
      _webEncoding = (compression: compression, codecLibrary: lookup.file!.path);
      _preEncoding = dvPreEncodeAssets(
        source: Directory(p.join(flutterRoot, 'bin', 'cache', 'flutter_web_sdk', 'canvaskit')),
        cache: shared,
        compression: compression,
        codecLibrary: lookup.file!.path,
      )..ignore();
    }
    // Awaited where the binary is built; an error is reported there.
    compiled.ignore();
    _earlyServer = (studio: studio, compiled: compiled);
  }

  /// The backend compiled for [library], from the build cache when the
  /// compile's inputs are unchanged (see [dvServerCompileKey]).
  Future<DVCompiledServer> _compileServer(String root, File library,
      {required bool studio}) async {
    final Map<String, String> defines = _serverDefines(studio: studio);
    final DVBuildCache cache = _buildCache;
    String? key;
    final Directory kept =
        Directory(p.join(root, '.dart_tool', 'dartvel', 'server_compile_cache'));
    DVContentHash? inputs;
    final DVStageInputs stageInputs = DVStageInputs.of(root);
    // The Studio and plain compiles are two stages: each compares with its own last run.
    final String stage = studio ? 'server-compile-studio' : 'server-compile';
    if (cache.enabled) {
      final ProcessResult version =
          await Process.run('dart', <String>['--version'], runInShell: true);
      inputs = dvServerCompileInputs(
        root: root,
        defines: defines,
        units: dvServerLibraryLoadsUnits(library.path),
        dartVersion: '${version.stdout}${version.stderr}',
      );
      key = inputs.digest;
      final List<String>? changed = stageInputs.changedSince(stage, inputs.inputs);
      if (cache.restore('server-compile', key, kept)) {
        final DVCompiledServer? reused = dvReadCompiledServer(kept);
        kept.deleteSync(recursive: true);
        if (reused != null) {
          Logger.log('   ${dvStageSummary('Backend compile', reused: true, changed: changed)} Reused its output.');
          _stageReports['server-compile'] = DVStageReport(reused: true, changed: changed);
          stageInputs.save(stage, inputs.inputs, key: key);
          return reused;
        }
      }
      Logger.log('   ${dvStageSummary('Backend compile', reused: false, changed: changed)}');
      _stageReports['server-compile'] = DVStageReport(reused: false, changed: changed);
    }
    final DVCompiledServer compiled = await dvStartServerCompile(
      root: root,
      library: library,
      units: true,
      defines: defines,
      run: _serverRun,
    );
    if (key != null && compiled.ok && compiled.executable != null) {
      dvWriteCompiledServer(compiled, kept);
      cache.store('server-compile', key, kept);
      kept.deleteSync(recursive: true);
      stageInputs.save(stage, inputs!.inputs, key: key);
    }
    return compiled;
  }

  /// Compiles the generated backend into build/server with its native
  /// server library inside: the web-server build's executable, at the path
  /// `dartvel deploy`'s image runs as /app/server and `dartvel infra`'s units
  /// start as /opt/<app>/server.
  Future<DVBuildTargetResult> _buildServerBinary(String root,
      {required DVAdminMount? admin, required DVDocsMount? docs}) async {
    Logger.log('🔨 Compiling the backend into one executable...');
    final host = dvHostServerLibrary();
    final DVServerLibraryLookup lookup =
        dvLocateServerLibrary(root, subdir: host.subdir, name: host.name);
    if (lookup.file == null) {
      Logger.log('⚠️  build/server not written: ${lookup.problem}');
      return DVBuildTargetResult.skipped;
    }
    // Finished before the pack reads the cache it writes into.
    try {
      await _preEncoding;
    } on Object catch (error) {
      Logger.log('   ⚠ Encoding Flutter\'s engine files ahead failed ($error); '
          'the pack encodes them.');
    }
    if (_webPreEncodings.isNotEmpty) {
      await Future.wait(_webPreEncodings);
      _timings.add('web output encoded ahead', _webPreEncodingTime,
          beside: true, depth: 1, detail: '$_webPreEncoded file(s)');
    }
    final DVServerBinaryResult result = await dvBuildServerBinary(
      root: root,
      library: lookup.file!,
      // Everything the web-server build wrote, carried inside the binary.
      webRoot: p.join(root, 'build', 'web'),
      // The dashboard this build wrote, in a section of its own and never
      // among the web files, served by the binary at its mount.
      admin: admin,
      // Studio's data (the project graph and page structures): protected, in
      // the pack apart from the web files. Studio's code: in memory.
      adminRoot: p.join(root, dvStudioDataDirectory),
      studioPartsRoot: p.join(root, dvStudioPartsDirectory),
      // The documentation site: protected, in the pack under docs/.
      docs: docs,
      docsRoot: p.join(root, 'build', 'web', dvDocsPagesDirectory),
      // dartvel.web.server.compression: how the web files are kept inside.
      compression: _packCompression(root),
      // Deferred imports compile to code units carried inside the binary and
      // mapped when first used, where the host can build them.
      units: true,
      // A build that serves no Studio compiles none of it: every reference
      // the generated backend makes is behind this.
      defines: _serverDefines(studio: admin != null),
      run: _serverRun,
      encodingCache: _assetEncodings,
      // Started beside Flutter's build when the Studio it was started for is
      // the Studio this build serves; otherwise compiled now.
      compiling: _earlyServer != null && _earlyServer!.studio == (admin != null)
          ? _earlyServer!.compiled
          : _compileServer(root, lookup.file!, studio: admin != null),
    );
    for (final String line in result.lines) {
      Logger.log('   $line');
    }
    if (!result.ok) {
      return DVBuildTargetResult.failed;
    }
    return DVBuildTargetResult.succeeded;
  }

  /// `dartvel.web.server`, or nothing.
  Map<Object?, Object?> _webServerSection(String root) {
    final Object? web = _dartvelSection(root)['web'];
    final Object? server = web is Map ? web['server'] : null;
    return server is Map ? server : const <Object?, Object?>{};
  }

  /// Assembles an eLinux release bundle from the desktop release build.
  ///
  /// See build/elinux_bundle.dart for why this does not go through
  /// flutter-elinux: that tool is pinned to Flutter 3.29.3, fifteen minor
  /// versions behind Dartvel's floor, and a release bundle does not need it.
  Future<DVBuildTargetResult> _buildELinuxBundle({
    required String root,
    required String arch,
    required bool isRelease,
    required String buildMode,
    required Duration? timeout,
    required String? target,
  }) async {
    if (!isRelease) {
      // Refused rather than approximated. A debug desktop bundle carries
      // kernel_blob.bin and no libapp.so, and the only engine obtainable
      // without building one is the release build, which has no interpreter to
      // run kernel with — so the result would look complete and never start.
      Logger.log('⏭️  Skipping sony-elinux: only release bundles can be '
          'assembled. Debug and profile need an engine built for those modes, '
          'which is not published as a standalone embedder artifact.');
      return DVBuildTargetResult.skipped;
    }

    final artifacts =
        '${dartvelToolchainRoot(resolveToolchainHome())}/dartvel_elinux/artifacts';
    final backend = ELinuxBackend.wayland;
    if (!File('$artifacts/${backend.executable}').existsSync()) {
      Logger.log('⏭️  Skipping sony-elinux: the embedder artifacts are not '
          'installed at $artifacts. Build them with the "Embedder artifacts" '
          'workflow and unpack the result there.');
      return DVBuildTargetResult.skipped;
    }

    // The desktop build supplies the app, the assets and the AOT library.
    Logger.log('🔨 Building the host bundle sony-elinux assembles from...');
    final desktop = await _buildPlatform(
      'linux',
      buildMode,
      timeout: timeout,
      target: target,
      splitPerAbi: false,
      buildNumber: null,
      buildName: null,
      obfuscate: false,
      treeShakeIcons: true,
    );
    if (desktop != DVBuildTargetResult.succeeded) {
      Logger.log('❌ sony-elinux: the host build it assembles from failed');
      return DVBuildTargetResult.failed;
    }

    // The desktop build is host-native, so the bundle architecture is the
    // host's. Requesting another is refused rather than assembled from a
    // directory that will not exist.
    final String bundleArch;
    try {
      bundleArch = elinuxAssemblyArch(
        requested: arch,
        host: _hostArchitecture(),
      );
    } on UnsupportedError catch (error) {
      Logger.log('❌ sony-elinux: ${error.message}');
      return DVBuildTargetResult.failed;
    }

    final desktopBundle = '$root/build/linux/$bundleArch/release/bundle';
    final outDir = '$root/build/elinux/$bundleArch/release/bundle';

    final List<ELinuxCopy> plan;
    try {
      plan = elinuxAssemblyPlan(
        desktopBundle: desktopBundle,
        artifacts: artifacts,
        backend: backend,
        mode: ELinuxMode.release,
      );
    } on UnsupportedError catch (error) {
      Logger.log('❌ sony-elinux: ${error.message}');
      return DVBuildTargetResult.failed;
    }

    Directory(outDir).createSync(recursive: true);
    for (final copy in plan) {
      final destination = '$outDir/${copy.to}';
      Directory(p.dirname(destination)).createSync(recursive: true);
      final source = Directory(copy.from);
      if (source.existsSync()) {
        _copyDirectory(source, Directory(destination));
        continue;
      }
      final file = File(copy.from);
      if (!file.existsSync()) {
        // Naming the missing piece, because an incomplete bundle is still a
        // directory and fails on the device instead of here.
        Logger.log('❌ sony-elinux: ${copy.from} is missing');
        return DVBuildTargetResult.failed;
      }
      file.copySync(destination);
    }

    // An eLinux image with a desktop shell reads the same desktop entry and
    // MIME info a Linux desktop does; one without a shell ignores them.
    final DVDesktopWrite elinuxDesktop = dvWriteLinuxDesktopFiles(root, outDir);
    for (final String problem in elinuxDesktop.problems) {
      Logger.log('⚠️  $problem');
    }

    // Boot-to-app: the declaration says the target's supervisor starts the
    // application, and on an eLinux image that supervisor is systemd. Without
    // the unit the image boots to a console.
    final DVSupervisorWrite supervisor = dvWriteSupervisorUnit(
      root,
      outDir,
      executable: backend.executable,
    );
    for (final String problem in supervisor.problems) {
      Logger.log('⚠️  $problem');
    }

    Logger.log('✅ sony-elinux bundle assembled at $outDir');
    Logger.log('   ${backend.executable} + engine + libapp.so, no GUI stack');
    if (supervisor.written.isNotEmpty) {
      Logger.log('   ${supervisor.written.join(', ')}: install under '
          '/etc/systemd/system and enable it.');
    }
    return DVBuildTargetResult.succeeded;
  }

  /// The architecture this machine builds natively for.
  /// The desktop entry and MIME info for file associations and app links,
  /// next to the binary. What a package installs into the system's
  /// applications and mime directories; what a developer copies there by
  /// hand to try an association.
  /// Node in a desktop bundle, for a module that runs in it there. False
  /// when one needs it and the host has none: an application whose module
  /// throws on first use is not a build that succeeded.
  bool _bundleNodeRuntime(String root, String platform) {
    final String? bundle = switch (platform) {
      'linux' => '$root/build/linux/${_hostArchitecture()}/release/bundle',
      'windows' => '$root/build/windows/x64/runner/Release',
      'macos' => () {
          final Directory products =
              Directory('$root/build/macos/Build/Products/Release');
          if (!products.existsSync()) return null;
          for (final FileSystemEntity e in products.listSync()) {
            if (e is Directory && e.path.endsWith('.app')) {
              return '${e.path}/Contents/MacOS';
            }
          }
          return null;
        }(),
      _ => null,
    };
    if (bundle == null || !Directory(bundle).existsSync()) return true;
    final DVNodeBundle result = dvBundleNodeRuntime(root, bundle,
        node: dvHostNode(), linux: platform == 'linux');
    if (result.problem != null) {
      Logger.log('❌ ${result.problem}');
      return false;
    }
    if (result.modules.isNotEmpty) {
      Logger.log('   Bundled Node for ${result.modules.join(', ')}.');
    }
    return true;
  }

  void _writeLinuxDesktopFiles(String root) {
    final String bundle = '$root/build/linux/${_hostArchitecture()}/release/bundle';
    if (!Directory(bundle).existsSync()) return;
    final DVDesktopWrite result = dvWriteLinuxDesktopFiles(root, bundle);
    for (final String problem in result.problems) {
      Logger.log('⚠️  $problem');
    }
    Logger.log('   Wrote ${result.written.join(', ')} under the bundle.');
    _writeLinuxAppShortcuts(root, bundle);
  }

  /// dartvel.appShortcuts as the desktop entry's actions. A separate step
  /// over the entry the file-association writer produced, so the two
  /// declarations stay in their own code.
  void _writeLinuxAppShortcuts(String root, String bundle) {
    final List<DVAppShortcut> shortcuts = _appShortcuts(root);
    final String app = _packageName(root) ?? 'dartvel_app';
    final File entry = File('$bundle/$app.desktop');
    if (!entry.existsSync()) return;
    final String before = entry.readAsStringSync();
    final RegExpMatch? exec = RegExp(r'^Exec=(.*?)( %U)?$', multiLine: true).firstMatch(before);
    if (exec == null) return;
    final String after = dvDesktopShortcutActions(before, shortcuts, exec: exec.group(1)!);
    if (after != before) entry.writeAsStringSync(after);
    if (shortcuts.isNotEmpty) Logger.log('   App shortcuts: ${shortcuts.length} desktop action(s).');
  }

  /// `dartvel.appShortcuts`, its problems logged once per build step.
  List<DVAppShortcut> _appShortcuts(String root) {
    final DVAppShortcutsConfig config = dvAppShortcutsOf(_dartvelSection(root));
    for (final String problem in config.problems) {
      Logger.log('⚠️  $problem');
    }
    if (config.shortcuts.isNotEmpty) {
      final List<String> routes = _generatedRoutes(root);
      if (routes.isNotEmpty) {
        for (final String unknown in dvAppShortcutUnknownRoutes(config.shortcuts, routes)) {
          Logger.log('⚠️  dartvel.appShortcuts: $unknown is not a page of this application.');
        }
      }
    }
    return config.shortcuts;
  }

  List<Map<String, Object?>> _pwaShortcuts(String root) {
    final List<DVAppShortcut> shortcuts = _appShortcuts(root);
    final String web = p.join(root, 'build', 'web');
    return dvPwaShortcuts(shortcuts, iconSizes: <String, int>{
      for (final DVAppShortcut shortcut in shortcuts)
        if (shortcut.icon != null && dvPngSize(File(p.join(web, shortcut.icon!))) != null)
          shortcut.icon!: dvPngSize(File(p.join(web, shortcut.icon!)))!,
    });
  }

  void _writeAndroidAppShortcuts(String root) {
    final File manifest = File(p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    final String text = manifest.existsSync() ? manifest.readAsStringSync() : '';
    final List<DVAppShortcut> shortcuts = _appShortcuts(root);
    final DVAppShortcutsWrite result =
        dvWriteAndroidAppShortcuts(root, shortcuts, package: _androidPackage(root, text));
    for (final String problem in result.problems) {
      Logger.log('⚠️  $problem');
    }
    if (shortcuts.isNotEmpty && result.problems.isEmpty) {
      Logger.log('   App shortcuts: ${shortcuts.length} on the launcher icon.');
    }
  }

  /// `dartvel.android.launcher: true`: the HOME filter and the `<queries>`
  /// a home-screen app needs (see android_home_launcher.dart).
  /// dartvel.timers: the receiver that rings a DV.Timers timer from the
  /// operating system, beside MainActivity, and its manifest entries. Taken
  /// back out when the setting is turned off.
  void _writeAndroidTimers(String root) {
    final File manifest = File(p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (!manifest.existsSync()) return;
    final bool enabled = dvTimersEnabled(_dartvelSection(root));
    final Directory kotlin = Directory(p.join(root, 'android', 'app', 'src', 'main', 'kotlin'));
    final List<File> activities = kotlin.existsSync()
        ? kotlin.listSync(recursive: true).whereType<File>().where((File file) => p.basename(file.path) == 'MainActivity.kt').toList()
        : <File>[];
    final String? package = activities.isEmpty
        ? null
        : RegExp(r'^package\s+([\w.]+)', multiLine: true).firstMatch(activities.first.readAsStringSync())?.group(1);
    final bool writing = enabled && package != null;
    if (enabled && package == null) {
      Logger.log('⚠️  No MainActivity.kt naming a package, so dartvel.timers rings only while the app runs on Android.');
    }
    final String before = manifest.readAsStringSync();
    final String after = dvAndroidTimerManifest(before, enabled: writing);
    if (after != before) manifest.writeAsStringSync(after);
    for (final File activity in activities) {
      final File receiver = File(p.join(activity.parent.path, 'DartvelTimerReceiver.kt'));
      if (writing) {
        final String source = dvAndroidTimerReceiverSource(package);
        if (!receiver.existsSync() || receiver.readAsStringSync() != source) receiver.writeAsStringSync(source);
      } else if (receiver.existsSync() && receiver.readAsStringSync().contains('Written by dartvel build (dartvel.timers)')) {
        receiver.deleteSync();
      }
    }
  }

  /// `dartvel.android.tv`: the TV home row's filter, banner and optional
  /// features. The banner is drawn from the app's icon when the project has
  /// one (`dartvel.pwa.icon` or a known place), else the launcher icon.
  void _writeAndroidTv(String root) {
    final Map<Object?, Object?> section = _dartvelSection(root);
    final bool enabled = dvAndroidTvEnabled(section);
    final File manifest = File(p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    final File bannerFile = File(p.join(root, dvAndroidTvBannerPath));
    String banner = dvAndroidTvIconBanner;
    if (enabled) {
      final DVRgbaImage? art = dvLauncherArt(root);
      if (art != null) {
        bannerFile.parent.createSync(recursive: true);
        bannerFile.writeAsBytesSync(dvPngEncode(dvAndroidTvBannerImage(art, background: dvLauncherBackground(root))));
        banner = dvAndroidTvGeneratedBanner;
      } else if (bannerFile.existsSync()) {
        bannerFile.deleteSync();
      }
    } else if (bannerFile.existsSync()) {
      bannerFile.deleteSync();
    }
    if (!manifest.existsSync()) {
      if (enabled) Logger.log('⚠️  android/app/src/main/AndroidManifest.xml is not there, so dartvel.android.tv reaches nothing.');
      return;
    }
    final String before = manifest.readAsStringSync();
    final String after = dvAndroidTvManifest(before,
        enabled: enabled, launcher: dvAndroidHomeLauncherEnabled(section), banner: banner);
    if (after != before) manifest.writeAsStringSync(after);
    if (enabled) {
      Logger.log('   Android TV: listed on the TV home row, with '
          '${banner == dvAndroidTvGeneratedBanner ? 'a banner drawn from the app icon' : 'the launcher icon as its banner'}.');
    }
  }

  void _writeAndroidHomeLauncher(String root) {
    final File manifest = File(p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    final bool enabled = dvAndroidHomeLauncherEnabled(_dartvelSection(root));
    if (!manifest.existsSync()) {
      if (enabled) Logger.log('⚠️  android/app/src/main/AndroidManifest.xml is not there, so dartvel.android.launcher reaches nothing.');
      return;
    }
    final String before = manifest.readAsStringSync();
    // Android TV lists the app by its banner: one drawn from the app icon.
    final String? banner = enabled ? dvWriteAndroidTvBanner(root) : null;
    final String after = dvAndroidHomeLauncherManifest(before,
        enabled: enabled, banner: banner ?? '@mipmap/ic_launcher');
    if (after != before) manifest.writeAsStringSync(after);

    // The wallpaper behind the app, in both window themes, light and dark.
    for (final String values in dvAndroidHomeLauncherStylesFolders) {
      final File styles = File(p.join(root, 'android', 'app', 'src', 'main', 'res', values, 'styles.xml'));
      if (!styles.existsSync()) continue;
      final String text = styles.readAsStringSync();
      final String written = dvAndroidHomeLauncherStyles(text, enabled: enabled);
      if (written != text) styles.writeAsStringSync(written);
    }
    final Directory kotlin = Directory(p.join(root, 'android', 'app', 'src', 'main', 'kotlin'));
    final List<File> activities = kotlin.existsSync()
        ? kotlin.listSync(recursive: true).whereType<File>().where((File file) => p.basename(file.path) == 'MainActivity.kt').toList()
        : <File>[];
    for (final File activity in activities) {
      final String text = activity.readAsStringSync();
      final String? written = dvAndroidHomeLauncherActivity(text, enabled: enabled);
      if (written == null) {
        Logger.log('⚠️  ${p.relative(activity.path, from: root)} is not Flutter\'s own MainActivity, so the wallpaper will not show through. Its Flutter surface needs BackgroundMode.transparent.');
      } else if (written != text) {
        activity.writeAsStringSync(written);
      }
    }
    if (enabled && activities.isEmpty) {
      Logger.log('⚠️  No MainActivity.kt under android/app/src/main/kotlin, so the wallpaper will not show through.');
    }
    if (enabled) Logger.log('   Home screen: this app can be chosen as the phone\'s home app, over the phone\'s wallpaper.');
    // The opt-in Recents service: its declaration, what it asks the system
    // for, what Settings says about it, and its source beside MainActivity.
    final bool recents = dvAndroidRecentsServiceEnabled(_dartvelSection(root));
    final String withLauncher = manifest.readAsStringSync();
    final String withService = dvAndroidRecentsServiceManifest(withLauncher, enabled: recents && activities.isNotEmpty);
    if (withService != withLauncher) manifest.writeAsStringSync(withService);
    final String res = p.join(root, 'android', 'app', 'src', 'main', 'res');
    final List<File> serviceFiles = <File>[
      File(p.join(res, 'xml', 'dartvel_recents_service.xml')),
      File(p.join(res, 'values', 'dartvel_recents_service.xml')),
      for (final File activity in activities) File(p.join(activity.parent.path, 'DartvelRecentsService.kt')),
    ];
    if (recents && activities.isNotEmpty) {
      final String? label = RegExp(r'<application[^>]*android:label="([^"@][^"]*)"').firstMatch(withService)?.group(1);
      final String? package = RegExp(r'^package\s+([\w.]+)', multiLine: true).firstMatch(activities.first.readAsStringSync())?.group(1);
      if (package == null) {
        Logger.log('⚠️  MainActivity.kt names no package, so dartvel.android.recentsService was not written.');
      } else {
        final List<String> contents = <String>[dvAndroidRecentsServiceConfig, dvAndroidRecentsServiceStrings(label ?? 'This app'), dvAndroidRecentsServiceSource(package)];
        for (int index = 0; index < contents.length; index++) {
          serviceFiles[index].parent.createSync(recursive: true);
          if (!serviceFiles[index].existsSync() || serviceFiles[index].readAsStringSync() != contents[index]) serviceFiles[index].writeAsStringSync(contents[index]);
        }
        Logger.log('   Recents service: once turned on in Accessibility settings, the Recents button shows this app\'s own Recents.');
      }
    } else {
      for (final File written in serviceFiles) {
        if (written.existsSync() && written.readAsStringSync().contains('Written by dartvel build (dartvel.android.recentsService)')) written.deleteSync();
      }
    }
    // The badge service: its declaration, the name Settings shows under
    // notification access, and its source beside MainActivity.
    final bool badges = dvAndroidBadgeServiceEnabled(_dartvelSection(root));
    final String beforeBadges = manifest.readAsStringSync();
    final String withBadges = dvAndroidBadgeServiceManifest(beforeBadges, enabled: badges && activities.isNotEmpty);
    if (withBadges != beforeBadges) manifest.writeAsStringSync(withBadges);
    final List<File> badgeFiles = <File>[
      File(p.join(res, 'values', 'dartvel_badge_service.xml')),
      for (final File activity in activities) File(p.join(activity.parent.path, 'DartvelBadgeService.kt')),
    ];
    if (badges && activities.isNotEmpty) {
      final String? label = RegExp(r'<application[^>]*android:label="([^"@][^"]*)"').firstMatch(withBadges)?.group(1);
      final String? package = RegExp(r'^package\s+([\w.]+)', multiLine: true).firstMatch(activities.first.readAsStringSync())?.group(1);
      if (package == null) {
        Logger.log('⚠️  MainActivity.kt names no package, so dartvel.android.notificationBadges was not written.');
      } else {
        final List<String> contents = <String>[dvAndroidBadgeServiceStrings(label ?? 'This app'), dvAndroidBadgeServiceSource(package)];
        for (int index = 0; index < contents.length; index++) {
          badgeFiles[index].parent.createSync(recursive: true);
          if (!badgeFiles[index].existsSync() || badgeFiles[index].readAsStringSync() != contents[index]) badgeFiles[index].writeAsStringSync(contents[index]);
        }
        Logger.log('   Notification badges: once notification access is given, apps with notifications show a badge.');
      }
    } else {
      for (final File written in badgeFiles) {
        if (written.existsSync() && written.readAsStringSync().contains('Written by dartvel build (dartvel.android.notificationBadges)')) written.deleteSync();
      }
    }
  }

  void _writeIosAppShortcuts(String root) {
    final List<DVAppShortcut> shortcuts = _appShortcuts(root);
    final DVAppShortcutsWrite result =
        dvWriteIosAppShortcuts(root, shortcuts, launchUrlKey: dvIosLaunchUrlKey);
    for (final String problem in result.problems) {
      Logger.log('⚠️  $problem');
    }
    if (shortcuts.isNotEmpty) {
      Logger.log('   App shortcuts: ${shortcuts.length} Home Screen quick action(s).');
    }
  }

  /// The manifest entries and the device-admin component a declared kiosk
  /// needs on Android.
  ///
  /// The specification's production path is an artifact that starts in kiosk
  /// at boot, with no window of unlocked UI at startup, and on Android that
  /// is a lock-task launcher: a HOME activity so the home button does not
  /// leave, and a device-admin receiver for `dpm set-device-owner` to point
  /// at so lock task is silent rather than a dialog nobody is there to
  /// answer.
  /// The provider that holds the application Context for the JNI bindings.
  ///
  /// Written for every Android build rather than for kiosks alone: every
  /// binding Dartvel has on Android -- clipboard, haptics, sharing,
  /// notifications, the kiosk -- reaches the platform through a Context, and
  /// without this there is none to reach it through. That is not a theory:
  /// they were all dead on a real device, because they were written against
  /// a package:jni symbol that is declared in a header and never defined.
  void _writeAndroidContextProvider(String root, String buildMode) {
    final File manifest = File(
        p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (!manifest.existsSync()) {
      Logger.log('⚠️  android/app/src/main/AndroidManifest.xml is not there, '
          'so the platform bindings will have no Context.');
      return;
    }
    final String before = manifest.readAsStringSync();
    final String after = dvAndroidContextProviderManifest(before);
    if (after != before) manifest.writeAsStringSync(after);

    final File source = File(p.join(root, dvAndroidContextProviderPath));
    source.parent.createSync(recursive: true);
    source.writeAsStringSync(dvAndroidContextProviderSource());

    // The provider installs the JVM crash handler, so the class it calls is
    // written beside it. Switched off, per build mode, by dartvel.crashes.
    bool crashesOn = true;
    try {
      crashesOn = dvSymbolsProject(root).crashes.enabledIn(switch (buildMode) {
        '--release' => DVCrashBuildMode.release,
        '--profile' => DVCrashBuildMode.profile,
        _ => DVCrashBuildMode.debug,
      });
    } on ArgumentError {
      // Reported where dartvel.crashes is read strictly.
    }
    final File crashHandler = File(p.join(root, dvAndroidCrashHandlerPath));
    crashHandler.parent.createSync(recursive: true);
    crashHandler.writeAsStringSync(dvAndroidCrashHandlerSource(
      release: dvSymbolsProject(root).release,
      enabled: crashesOn,
    ));
  }

  /// Writes what an Android development build needs to pair with `dartvel
  /// dev`, or says why it cannot and returns false.
  ///
  /// The Java goes into the debug source set, so the profile and release
  /// builds of the same project never compile it.
  bool _writeAndroidDevClient(String root, String? target) {
    final DVDevClientManifest manifest;
    try {
      manifest = dvProjectDevClientManifest(root, 'android');
    } on DVDevClientProjectException catch (error) {
      Logger.log('❌ ${error.message}');
      return false;
    }
    final Object? name = readPubspecYaml(root)?['name'];
    if (name is! String || name.isEmpty) {
      Logger.log('❌ pubspec.yaml names no package, so the development '
          'entrypoint cannot import the application.');
      return false;
    }
    final File manifestFile = File(p.join(root, dvAndroidDebugManifestPath));
    final String? before =
        manifestFile.existsSync() ? manifestFile.readAsStringSync() : null;
    final Map<String, String> files = <String, String>{
      dvAndroidDebugManifestPath: dvAndroidDevClientDebugManifest(before),
      dvAndroidDevTunnelPath: dvAndroidDevTunnelSource(),
      dvAndroidDevClientPath: dvAndroidDevClientSource(manifest),
      dvAndroidDevPairActivityPath: dvAndroidDevPairActivitySource(),
      dvDevelopmentEntrypoint: dvDevelopmentEntrypointSource(
        package: name,
        target: target ?? 'lib/main.dart',
      ),
    };
    for (final MapEntry<String, String> file in files.entries) {
      File(p.join(root, file.key))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(file.value);
    }
    Logger.log('   Development build: pairs with `dartvel dev` '
        '(${manifest.bindings.length} bindings recorded).');
    return true;
  }

  /// Writes what an iOS or macOS development build needs to pair with
  /// `dartvel dev`, or says why it cannot and returns false.
  ///
  /// The tunnel, the development Info.plist carrying the dartvel-dev scheme
  /// and, on macOS, entitlements that let the sandbox connect out -- each
  /// wired into the Debug configuration of the Xcode project only.
  bool _writeAppleDevClient(String root, String platform, String? target) {
    final DVDevClientManifest manifest;
    try {
      manifest = dvProjectDevClientManifest(root, platform);
    } on DVDevClientProjectException catch (error) {
      Logger.log('❌ ${error.message}');
      return false;
    }
    final Object? name = readPubspecYaml(root)?['name'];
    if (name is! String || name.isEmpty) {
      Logger.log('❌ pubspec.yaml names no package, so the development '
          'entrypoint cannot import the application.');
      return false;
    }
    final File project =
        File(p.join(root, platform, 'Runner.xcodeproj', 'project.pbxproj'));
    final File info = File(p.join(root, platform, 'Runner', 'Info.plist'));
    if (!project.existsSync() || !info.existsSync()) {
      Logger.log('❌ $platform/Runner.xcodeproj or $platform/Runner/Info.plist '
          'is not there, so a development build has nowhere to put the tunnel.');
      return false;
    }
    final Map<String, String> files = <String, String>{
      p.join(platform, 'Runner', dvAppleDevTunnelFile):
          dvAppleDevTunnelSource(manifest),
      p.join(platform, dvAppleDevelopmentInfoPlistPath):
          dvAppleDevelopmentInfoPlist(info.readAsStringSync()),
      dvDevelopmentEntrypoint: dvDevelopmentEntrypointSource(
        package: name,
        target: target ?? 'lib/main.dart',
      ),
    };
    if (platform == 'macos') {
      final File debug =
          File(p.join(root, platform, 'Runner', 'DebugProfile.entitlements'));
      if (debug.existsSync()) {
        files[p.join(platform, dvMacosDevelopmentEntitlementsPath)] =
            dvMacosDevelopmentEntitlements(debug.readAsStringSync());
      }
    }
    for (final MapEntry<String, String> file in files.entries) {
      File(p.join(root, file.key))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(file.value);
    }
    final String before = project.readAsStringSync();
    final String after = dvApplePbxprojWithDevClient(before, enabled: true);
    if (after != before) project.writeAsStringSync(after);
    Logger.log('   Development build: pairs with `dartvel dev` '
        '(${manifest.bindings.length} bindings recorded).');
    return true;
  }

  /// Writes what a Linux development build needs to pair with `dartvel dev`,
  /// or says why it cannot and returns false: the tunnel, and the block in
  /// the runner's CMakeLists.txt that compiles it into Debug builds.
  bool _writeLinuxDevClient(String root, String? target) {
    final DVDevClientManifest manifest;
    try {
      manifest = dvProjectDevClientManifest(root, 'linux');
    } on DVDevClientProjectException catch (error) {
      Logger.log('❌ ${error.message}');
      return false;
    }
    final Object? name = readPubspecYaml(root)?['name'];
    if (name is! String || name.isEmpty) {
      Logger.log('❌ pubspec.yaml names no package, so the development '
          'entrypoint cannot import the application.');
      return false;
    }
    final File cmake = File(p.join(root, dvLinuxRunnerCmakePath));
    if (!cmake.existsSync()) {
      Logger.log('❌ $dvLinuxRunnerCmakePath is not there, so a development '
          'build has nowhere to compile the tunnel.');
      return false;
    }
    final String before = cmake.readAsStringSync();
    final String after = dvLinuxRunnerCmakeWithDevClient(before, enabled: true);
    if (!after.contains('dartvel_dev_client.cc')) {
      Logger.log('❌ $dvLinuxRunnerCmakePath has no add_executable(\${BINARY_NAME} '
          '...) this recognises, so the tunnel was not added.');
      return false;
    }
    final Map<String, String> files = <String, String>{
      dvLinuxDevTunnelPath: dvLinuxDevTunnelSource(manifest),
      dvDevelopmentEntrypoint: dvDevelopmentEntrypointSource(
        package: name,
        target: target ?? 'lib/main.dart',
      ),
    };
    for (final MapEntry<String, String> file in files.entries) {
      File(p.join(root, file.key))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(file.value);
    }
    if (after != before) cmake.writeAsStringSync(after);
    Logger.log('   Development build: pairs with `dartvel dev` when launched '
        'with the link it prints (${manifest.bindings.length} bindings '
        'recorded).');
    return true;
  }

  /// Writes what a Windows development build needs to pair with `dartvel
  /// dev`, or says why it cannot and returns false: the tunnel, and the line
  /// in the runner's CMakeLists.txt that adds it to the Debug configuration.
  bool _writeWindowsDevClient(String root, String? target) {
    final DVDevClientManifest manifest;
    try {
      manifest = dvProjectDevClientManifest(root, 'windows');
    } on DVDevClientProjectException catch (error) {
      Logger.log('❌ ${error.message}');
      return false;
    }
    final Object? name = readPubspecYaml(root)?['name'];
    if (name is! String || name.isEmpty) {
      Logger.log('❌ pubspec.yaml names no package, so the development '
          'entrypoint cannot import the application.');
      return false;
    }
    final File cmake = File(p.join(root, dvWindowsRunnerCmakePath));
    if (!cmake.existsSync()) {
      Logger.log('❌ $dvWindowsRunnerCmakePath is not there, so a development '
          'build has nowhere to compile the tunnel.');
      return false;
    }
    final String before = cmake.readAsStringSync();
    final String after = dvWindowsRunnerCmakeWithDevClient(before, enabled: true);
    if (!after.contains('dartvel_dev_client.cpp')) {
      Logger.log('❌ $dvWindowsRunnerCmakePath has no add_executable(\${BINARY_NAME} '
          '...) this recognises, so the tunnel was not added.');
      return false;
    }
    final Map<String, String> files = <String, String>{
      dvWindowsDevTunnelPath: dvWindowsDevTunnelSource(manifest),
      dvDevelopmentEntrypoint: dvDevelopmentEntrypointSource(
        package: name,
        target: target ?? 'lib/main.dart',
      ),
    };
    for (final MapEntry<String, String> file in files.entries) {
      File(p.join(root, file.key))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(file.value);
    }
    if (after != before) cmake.writeAsStringSync(after);
    Logger.log('   Development build: pairs with `dartvel dev` when launched '
        'with the link it prints (${manifest.bindings.length} bindings '
        'recorded).');
    return true;
  }

  void _stripWindowsDevClient(String root) {
    final File cmake = File(p.join(root, dvWindowsRunnerCmakePath));
    if (!cmake.existsSync()) return;
    final String before = cmake.readAsStringSync();
    final String after = dvWindowsRunnerCmakeWithDevClient(before, enabled: false);
    if (after != before) cmake.writeAsStringSync(after);
  }

  void _stripLinuxDevClient(String root) {
    final File cmake = File(p.join(root, dvLinuxRunnerCmakePath));
    if (!cmake.existsSync()) return;
    final String before = cmake.readAsStringSync();
    final String after = dvLinuxRunnerCmakeWithDevClient(before, enabled: false);
    if (after != before) cmake.writeAsStringSync(after);
  }

  void _stripAppleDevClient(String root, String platform) {
    final File project =
        File(p.join(root, platform, 'Runner.xcodeproj', 'project.pbxproj'));
    if (!project.existsSync()) return;
    final String before = project.readAsStringSync();
    final String after = dvApplePbxprojWithDevClient(before, enabled: false);
    if (after != before) project.writeAsStringSync(after);
  }

  /// The Activity the permission dialog, the camera and the picker come back
  /// to, and the permissions the project asked for.
  ///
  /// Written for every Android build, like the Context provider: the picker
  /// and the permission dialog itself need no permission, so an application
  /// that declares nothing still gets working `media.pick` and
  /// `permissions.request`. What the pubspec list adds is the manifest lines
  /// without which a runtime request is refused instantly, with no dialog
  /// shown and the same answer a person tapping Deny gives.
  void _writeAndroidBilling(String root, {bool include = true}) {
    // Play Billing for DV.Purchases: the bridge Dart polls over JNI and the
    // library it is compiled against, only for a project that declares
    // dartvel.purchases. Both come back out when the declaration does, so an
    // application that stopped selling stops shipping the BILLING
    // permission the library adds to the manifest. [include] false takes
    // them out for a target that leaves purchases out.
    final bool sells = include && dvPurchasesDeclared(_dartvelSection(root));
    final File bridge = File(p.join(root, dvAndroidBillingBridgePath));
    if (sells) {
      bridge.parent.createSync(recursive: true);
      bridge.writeAsStringSync(dvAndroidBillingBridgeSource());
    } else if (bridge.existsSync()) {
      bridge.deleteSync();
    }
    for (final (String name, bool kotlinScript) in const <(String, bool)>[
      ('android/app/build.gradle.kts', true),
      ('android/app/build.gradle', false),
    ]) {
      final File gradle = File(p.join(root, name));
      if (!gradle.existsSync()) continue;
      final String before = gradle.readAsStringSync();
      final String after = dvAndroidGradleWithBilling(before,
          include: sells, kotlinScript: kotlinScript);
      if (after != before) gradle.writeAsStringSync(after);
      if (sells) Logger.log('   Purchases: Google Play Billing linked.');
      return;
    }
    if (sells) {
      Logger.log('⚠️  dartvel.purchases is declared and there is no '
          'android/app/build.gradle to add Play Billing to.');
    }
  }

  /// DV.Calls on Android: the bridge Dart polls over JNI, the WebRTC library
  /// and the manifest lines a call needs, only for a project that declares
  /// dartvel.calls. All three come back out when the declaration does.
  void _writeAndroidCalls(String root) {
    final bool calls = dvCallsDeclared(_dartvelSection(root));
    final File bridge = File(p.join(root, dvAndroidCallsBridgePath));
    if (calls) {
      bridge.parent.createSync(recursive: true);
      bridge.writeAsStringSync(dvAndroidCallsBridgeSource());
    } else if (bridge.existsSync()) {
      bridge.deleteSync();
    }
    final File manifest = File(p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (manifest.existsSync()) {
      final String before = manifest.readAsStringSync();
      final String after = dvAndroidCallsManifest(before, include: calls);
      if (after != before) manifest.writeAsStringSync(after);
    }
    for (final (String name, bool kotlinScript) in const <(String, bool)>[
      ('android/app/build.gradle.kts', true),
      ('android/app/build.gradle', false),
    ]) {
      final File gradle = File(p.join(root, name));
      if (!gradle.existsSync()) continue;
      final String before = gradle.readAsStringSync();
      final String after = dvAndroidGradleWithCalls(before, include: calls, kotlinScript: kotlinScript);
      if (after != before) gradle.writeAsStringSync(after);
      if (calls) Logger.log('   Calls: WebRTC linked, microphone declared (optional).');
      return;
    }
    if (calls) {
      Logger.log('⚠️  dartvel.calls is declared and there is no android/app/build.gradle to add WebRTC to.');
    }
  }

  /// Whether a build of [platform] compiles to WebAssembly: `dartvel.web.wasm`,
  /// on by default, for the two web targets only.
  /// How the binary keeps its web files: dartvel.web.server.compression,
  /// else brotli, else for a development build gzip (dartvel deploy --dev).
  DVAssetCompression _packCompression(String root) {
    final Object? declared = _webServerSection(root)['compression'];
    if (declared == null && _profile.isDevelopment) return DVAssetCompression.gzip;
    return dvAssetCompression(declared);
  }

  bool _webWasm(String root, String platform) {
    if (platform != 'web' && platform != 'web-server') return false;
    // A development build is the JavaScript app alone (dartvel deploy --dev).
    if (_profile.isDevelopment) return false;
    final Object? web = _dartvelSection(root)['web'];
    return dvWebWasm(web is Map ? web['wasm'] : null);
  }

  /// Which engines besides Chromium run the wasm app: `dartvel.web.wasm`,
  /// Safari 26.2+ and Firefox 147+ unless it turns them off.
  DVWasmEngines _webWasmEngines(String root) {
    final Object? web = _dartvelSection(root)['web'];
    return dvWebWasmEngines(web is Map ? web['wasm'] : null) ??
        DVWasmEngines.chromiumOnly;
  }

  /// The loader options Dartvel adds to the bootstrap of a wasm build
  /// ([dvBootstrapWithLoaderConfig]). A dart2js build is left alone: there
  /// is no wasm app to allow, and no deferred module to load.
  void _writeLoaderConfig(String root, String platform) {
    final File bootstrap =
        File(p.join(root, 'build', 'web', 'flutter_bootstrap.js'));
    if (!bootstrap.existsSync()) return;
    final String before = bootstrap.readAsStringSync();
    if (!dvBuildCompilesToWasm(before)) return;
    final DVWasmEngines engines = _webWasmEngines(root);
    final String after = dvBootstrapWithLoaderConfig(before, engines);
    if (after != before) bootstrap.writeAsStringSync(after);
    Logger.log('   WebAssembly: Chromium'
        '${engines.webkit ? ', Safari 26.2+' : ''}'
        '${engines.gecko ? ', Firefox 147+' : ''} run the wasm app; each '
        'deferred module is fetched once.');
  }

  /// `dartvel.web.deprecatedJsInterop`: false (refused in dart2js) by default.
  bool _webDeprecatedJsInterop(String root) {
    final Object? web = _dartvelSection(root)['web'];
    return dvWebDeprecatedJsInterop(
        web is Map ? web['deprecatedJsInterop'] : null);
  }

  /// Why `dartvel.web.wasm` stops a build of [platform], or null.
  String? _webRendererProblem(String root, String platform) {
    try {
      _webWasm(root, platform);
      if (platform == 'web' || platform == 'web-server') {
        _webDeprecatedJsInterop(root);
      }
    } on FormatException catch (error) {
      return error.message;
    }
    return null;
  }

  /// Why a release build of [platform] cannot be signed, or null when it can
  /// or [platform] is not built from the Android project.
  String? _androidReleaseKeyProblem(String root, String platform) {
    if (!const <String>{'android', 'fireos'}.contains(platform)) {
      return null;
    }
    try {
      return dvResolveAndroidSigning(
        root: root,
        config: DVAndroidReleaseConfig.parse(_dartvelSection(root)),
        environment: Platform.environment,
      ).problem;
    } on FormatException catch (error) {
      return error.message;
    }
  }

  /// The release defaults from `dartvel.android`: INTERNET, backup, the
  /// network security config, the R8 keep rules and release signing.
  void _writeAndroidRelease(String root, DVAndroidReleaseConfig config) {
    final File manifest = File(
        p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (!manifest.existsSync()) return;
    final String before = manifest.readAsStringSync();
    final String after = dvAndroidHardenedManifest(before, config);
    if (after != before) manifest.writeAsStringSync(after);

    final Map<String, String> files = <String, String>{
      dvAndroidNetworkSecurityConfigPath: dvAndroidNetworkSecurityConfig(
          config.cleartextHosts,
          development: false),
      // Debug and profile builds may also reach the machine they are
      // developed on; their resources override main's of the same name.
      dvAndroidDebugNetworkSecurityConfigPath: dvAndroidNetworkSecurityConfig(
          config.cleartextHosts,
          development: true),
      dvAndroidProfileNetworkSecurityConfigPath:
          dvAndroidNetworkSecurityConfig(config.cleartextHosts,
              development: true),
      dvAndroidBackupRulesPath:
          dvAndroidBackupRules(allowBackup: config.allowBackup),
      dvAndroidDataExtractionRulesPath:
          dvAndroidDataExtractionRules(allowBackup: config.allowBackup),
    };
    final File rules = File(p.join(root, dvAndroidProguardRulesPath));
    files[dvAndroidProguardRulesPath] = dvAndroidProguardRules(
        rules.existsSync() ? rules.readAsStringSync() : '');
    for (final MapEntry<String, String> file in files.entries) {
      File(p.join(root, file.key))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(file.value);
    }

    for (final (String name, bool kotlinScript) in const <(String, bool)>[
      ('android/app/build.gradle.kts', true),
      ('android/app/build.gradle', false),
    ]) {
      final File gradle = File(p.join(root, name));
      if (!gradle.existsSync()) continue;
      final String gradleBefore = gradle.readAsStringSync();
      final String gradleAfter =
          dvAndroidGradleWithSigning(gradleBefore, kotlinScript: kotlinScript);
      if (gradleAfter != gradleBefore) gradle.writeAsStringSync(gradleAfter);
      break;
    }
    Logger.log('   Android release: INTERNET ${config.internet ? 'declared' : 'not declared'}, '
        'backup ${config.allowBackup ? 'allowed (databases and Dartvel state excluded)' : 'off'}, '
        'cleartext ${config.cleartextHosts.isEmpty ? 'refused' : 'only to ${config.cleartextHosts.join(', ')}'}.');
  }

  /// The Play Data Safety answers, written next to the App Bundle so they
  /// are uploaded from the same place. A failure here does not fail a build
  /// that produced a good bundle; it is said instead.
  void _writeDataSafetyBesideBundle(String root, String buildMode) {
    final String? directory = dvPackageOutput(
        platform: 'android', format: 'aab', buildMode: buildMode);
    if (directory == null) return;
    try {
      final List<String> files = dvWriteDataSafetyFiles(
          root: root, directory: p.join(root, directory));
      Logger.log('   Play Data safety: wrote ${files.map(p.basename).join(' and ')} '
          'to $directory. Open the worksheet: every TODO in it is a question '
          'only you can answer.');
    } on Object catch (error) {
      Logger.log('⚠️  Play Data safety answers were not written: $error');
    }
  }

  /// What the code under lib/ uses of Dartvel's media.
  DVAndroidMediaUsage _androidMediaUsage(String root) =>
      dvAndroidMediaUsage(_libSources(root));

  /// The Dart files under lib/, read lazily.
  Iterable<String> _libSources(String root) {
    final Directory lib = Directory(p.join(root, 'lib'));
    if (!lib.existsSync()) return const <String>[];
    return lib
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart'))
        .map((File f) => f.readAsStringSync());
  }

  /// ExoPlayer, the media session and CameraX: their Java, Gradle
  /// dependencies and manifest lines, for an application whose code uses
  /// them, and none of it -- removed again -- for one that does not.
  void _writeAndroidMedia(String root) {
    final DVAndroidMediaUsage usage = _androidMediaUsage(root);
    final File manifest = File(
        p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (!manifest.existsSync()) return;
    final String before = manifest.readAsStringSync();
    final String after = dvAndroidMediaManifest(before, usage);
    if (after != before) manifest.writeAsStringSync(after);

    for (final String name in <String>['build.gradle.kts', 'build.gradle']) {
      final File gradle = File(p.join(root, 'android', 'app', name));
      if (!gradle.existsSync()) continue;
      final String was = gradle.readAsStringSync();
      final String now =
          dvAndroidMediaGradle(was, usage, kotlin: name.endsWith('.kts'));
      if (now != was) gradle.writeAsStringSync(now);
      break;
    }

    final Map<String, String> sources = dvAndroidMediaSources(usage);
    for (final String path in dvAndroidMediaAllPaths) {
      final File file = File(p.join(root, path));
      final String? source = sources[path];
      if (source == null) {
        if (file.existsSync()) file.deleteSync();
        continue;
      }
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(source);
    }
    if (usage.any) {
      Logger.log('   Media: ${<String>[
        if (usage.player)
          usage.background
              ? 'ExoPlayer and a background media session'
              : 'ExoPlayer',
        if (usage.camera) 'CameraX',
      ].join(' and ')} for the code under lib/.');
    }
  }

  /// The fingerprint or face prompt on Android: the DartvelBiometrics bridge
  /// behind DV.Platform.biometrics.authenticate(), for code that uses
  /// biometrics or a pubspec that declares the permission (the rule that
  /// declares USE_BIOMETRIC). Removed again when that stops being true.
  void _writeAndroidBiometrics(String root) {
    final bool wanted = dvAndroidBiometricBridgeWanted(
      sources: _libSources(root),
      declared: dvAndroidRequestedPermissions(_dartvelSection(root)),
    );
    final File bridge = File(p.join(root, dvAndroidBiometricBridgePath));
    if (wanted) {
      bridge.parent.createSync(recursive: true);
      bridge.writeAsStringSync(dvAndroidBiometricBridgeSource());
      Logger.log('   Fingerprint or face: the platform BiometricPrompt bridge written.');
    } else if (bridge.existsSync()) {
      bridge.deleteSync();
    }
  }

  /// A texted code's field on Android: the SMS User Consent bridge, its
  /// Activity and the Play services library, for code that asks for a texted
  /// code (DVInputKind.smsCode, askForCode(sentBy: .sms)) unless
  /// dartvel.smsCode.androidConsent is false. All three come back out when
  /// that stops being true.
  void _writeAndroidSmsCode(String root) {
    final bool wanted = dvSmsCodeAndroidWanted(_dartvelSection(root), _libSources(root));
    final File bridge = File(p.join(root, dvAndroidSmsCodeBridgePath));
    if (wanted) {
      bridge.parent.createSync(recursive: true);
      bridge.writeAsStringSync(dvAndroidSmsCodeBridgeSource());
    } else if (bridge.existsSync()) {
      bridge.deleteSync();
    }
    final File manifest = File(p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (manifest.existsSync()) {
      final String before = manifest.readAsStringSync();
      final String after = dvAndroidSmsCodeManifest(before, include: wanted);
      if (after != before) manifest.writeAsStringSync(after);
    }
    for (final (String name, bool kotlinScript) in const <(String, bool)>[
      ('android/app/build.gradle.kts', true),
      ('android/app/build.gradle', false),
    ]) {
      final File gradle = File(p.join(root, name));
      if (!gradle.existsSync()) continue;
      final String before = gradle.readAsStringSync();
      final String after = dvAndroidGradleWithSmsConsent(before, include: wanted, kotlinScript: kotlinScript);
      if (after != before) gradle.writeAsStringSync(after);
      if (wanted) Logger.log('   Texted codes: SMS User Consent (Google Play services) linked.');
      return;
    }
    if (wanted) {
      Logger.log('⚠️  The code asks for a texted code and there is no android/app/build.gradle to add the SMS User Consent API to.');
    }
  }

  /// Writes the Activity and permissions used by the capture bindings.
  void _writeAndroidCaptureBridge(String root) {
    final File manifest = File(
        p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (!manifest.existsSync()) {
      // The Context provider has already said so; saying it twice in one
      // build is noise.
      return;
    }

    final DVFileStorageConfig fileStorage =
        DVFileStorageConfig.parse(_dartvelSection(root)['fileStorage']);
    final List<String> requested = <String>{
      ...dvAndroidMediaPermissions(_androidMediaUsage(root)),
      // What the code uses that needs no pubspec line: biometrics, for
      // code that calls DV.Biometrics.
      ...dvAndroidCodePermissions(_libSources(root)),
      // dartvel.push.android implies the notifications permission, which
      // Android 13 and later will not show a banner without.
      ...dvAndroidPushPermissions(
        declared: _androidPushConfig(root) != null,
        requested: dvAndroidRequestedPermissions(_dartvelSection(root)),
      ),
    }.toList();
    // dartvel.fileStorage asks for its own, so a project declares what it
    // reads once rather than again under dartvel.android.permissions.
    for (final String name in dvFileStorageAndroidPermissionNames(fileStorage)) {
      if (!requested.contains(name)) requested.add(name);
    }
    for (final String note in dvFileStorageAndroidNotes(fileStorage)) {
      Logger.log('⚠️  $note');
    }
    final List<String> unknown = dvAndroidUnknownPermissions(requested);
    if (unknown.isNotEmpty) {
      Logger.log('⚠️  dartvel.android.permissions names ${unknown.join(', ')}, '
          'which Dartvel has no Android permission for. Nothing was declared '
          'for it, so a request at run time is refused with no dialog. The '
          'names it knows are ${dvAndroidPermissionNames.toList()..sort()}.');
    }

    final String before = manifest.readAsStringSync();
    final String after = dvAndroidCaptureManifest(before, requested);
    if (after != before) manifest.writeAsStringSync(after);

    for (final MapEntry<String, String> file in <String, String>{
      dvAndroidCaptureBridgePath: dvAndroidCaptureBridgeSource(),
      dvAndroidDragDropPath: dvAndroidDragDropSource(),
      dvAndroidBridgeActivityPath: dvAndroidBridgeActivitySource(),
      dvAndroidCaptureFilesPath: dvAndroidCaptureFilesSource(),
    }.entries) {
      final File source = File(p.join(root, file.key));
      source.parent.createSync(recursive: true);
      source.writeAsStringSync(file.value);
    }

    if (requested.isNotEmpty) {
      Logger.log('   Permissions declared: ${requested.join(', ')}.');
    }
  }

  /// dartvel.ads.admob: the AdMob app ID the Google Mobile Ads SDK reads
  /// from the Android manifest or the iOS Info.plist, in a marked block that
  /// comes back out when the declaration goes.
  void _writeAdMob(String root, String platform) {
    final DVAdMobSettings? admob = dvAdMobFromDartvel(_dartvelSection(root));
    final File target = File(platform == 'ios'
        ? p.join(root, 'ios', 'Runner', 'Info.plist')
        : p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (!target.existsSync()) return;
    final String before = target.readAsStringSync();
    final String after = platform == 'ios'
        ? dvInfoPlistWithAdMob(before, admob)
        : dvAndroidManifestWithAdMob(before, admob);
    if (after != before) target.writeAsStringSync(after);
    final String? id = platform == 'ios' ? admob?.iosAppId : admob?.androidAppId;
    if (id != null) Logger.log('   Ads: AdMob app ID $id written for $platform.');
  }

  /// `dartvel.fileStorage` into `<platform>/Runner/Info.plist` and, on macOS,
  /// both entitlements files, as marked blocks a later build replaces.
  /// Returns false, having said why, when the declaration has problems.
  bool _writeAppleFileStorage(String root, String platform) {
    final DVFileStorageConfig config =
        DVFileStorageConfig.parse(_dartvelSection(root)['fileStorage']);
    if (config.problems.isNotEmpty) {
      for (final String problem in config.problems) {
        Logger.log('❌ $problem');
      }
      return false;
    }
    final List<String> skipped = <String>[];
    final Map<String, Map<String, String>> files = <String, Map<String, String>>{
      p.join(platform, 'Runner', 'Info.plist'): dvFileStorageInfoPlistEntries(config, platform),
      if (platform == 'macos') ...<String, Map<String, String>>{
        p.join('macos', 'Runner', 'DebugProfile.entitlements'): dvFileStorageMacosEntitlements(config),
        p.join('macos', 'Runner', 'Release.entitlements'): dvFileStorageMacosEntitlements(config),
      },
    };
    for (final MapEntry<String, Map<String, String>> file in files.entries) {
      final File target = File(p.join(root, file.key));
      if (!target.existsSync()) {
        if (file.value.isNotEmpty) {
          Logger.log('⚠️  ${file.key} is not there, so dartvel.fileStorage could '
              'not be applied to it.');
        }
        continue;
      }
      final String before = target.readAsStringSync();
      final String after = dvWithFileStorageBlock(before, file.value, skipped: skipped);
      if (after != before) target.writeAsStringSync(after);
    }
    for (final String key in skipped.toSet()) {
      Logger.log('   dartvel.fileStorage: $key is already set in your $platform files, so yours is kept.');
    }
    if (platform == 'macos') {
      for (final String note in dvFileStorageMacosNotes(config)) {
        Logger.log('⚠️  $note');
      }
    }
    return true;
  }

  /// `dartvel.scene3d.enabled` into the file that switches Flutter GPU on
  /// for [platform], or back out of it when the project turned 3D off.
  void _writeScene3dGpu(String root, String platform) {
    final bool enabled = dvScene3dEnabled(_dartvelSection(root));
    final (String, String Function(String, {required bool enabled}))? target = switch (platform) {
      'android' || 'fireos' => (p.join('android', 'app', 'src', 'main', 'AndroidManifest.xml'), dvAndroidFlutterGpu),
      'ios' || 'macos' => (p.join(platform, 'Runner', 'Info.plist'), dvAppleFlutterGpu),
      'linux' => (p.join('linux', 'runner', 'my_application.cc'), dvLinuxFlutterGpu),
      'windows' => (p.join('windows', 'runner', 'main.cpp'), dvWindowsFlutterGpu),
      _ => null,
    };
    if (target == null) return;
    final File file = File(p.join(root, target.$1));
    if (!file.existsSync()) {
      if (enabled) {
        Logger.log('⚠️  ${target.$1} is not there, so dartvel.scene3d could not switch Flutter GPU on; '
            'scenes on $platform show their poster.');
      }
      return;
    }
    final String before = file.readAsStringSync();
    final String after = target.$2(before, enabled: enabled);
    if (after != before) file.writeAsStringSync(after);
    if (enabled && !after.contains('FlutterGPU') && !after.contains('flutter_gpu')) {
      Logger.log('⚠️  ${target.$1} has no place Dartvel recognises to switch Flutter GPU on; '
          'scenes on $platform show their poster.');
    }
  }

  /// The splash, into the platform files it lives in.
  void _writeNativeSplash(String root, String platform) {
    final DVSplash splash = DVSplash.of(root);
    _logSplash(splash, dvWriteNativeSplash(root, platform, splash));
  }

  /// The web splash, into the built index.html.
  void _writeWebSplash(String root) {
    final DVSplash splash = DVSplash.of(root);
    _logSplash(splash,
        dvWriteWebSplash(Directory(p.join(root, 'build', 'web')), splash));
  }

  /// The renderer, asked for by index.html as it parses: a preconnect to
  /// gstatic and a preload of the CanvasKit variant the loader will choose.
  ///
  /// None when the build's loader could fetch something else -- a `--wasm`
  /// build, or an application that tells the loader where CanvasKit is or
  /// which variant to use -- because a hint for the wrong file is a 7 MB
  /// download for nothing. A previous build's hints are removed then too.
  void _writeRendererHints(String root) {
    final Directory web = Directory(p.join(root, 'build', 'web'));
    final File index = File(p.join(web.path, 'index.html'));
    if (!index.existsSync()) return;
    final File bootstrap = File(p.join(web.path, 'flutter_bootstrap.js'));
    final DVRendererSource? source = bootstrap.existsSync()
        ? dvRendererSource(bootstrap.readAsStringSync())
        : null;
    final String before = index.readAsStringSync();
    final String after = dvApplyRendererHints(
        before, source == null ? null : dvRendererHints(source));
    if (after != before) index.writeAsStringSync(after);
    Logger.log(source == null
        ? '   Renderer hints: none; the loader is configured to fetch '
            'something this build cannot name safely.'
        : '   Renderer hints: ${source.wasm ? 'skwasm or CanvasKit' : 'CanvasKit'} '
            'from ${source.base} is preloaded from index.html.');
  }

  void _logSplash(DVSplash splash, DVSplashResult result) {
    for (final String problem in splash.problems) {
      Logger.log('⚠️  $problem');
    }
    if (result.written.isNotEmpty) {
      final String dark = splash.darkColor == splash.color
          ? ''
          : ', ${splash.darkColor} in dark mode';
      Logger.log('   Splash: ${splash.color}$dark; '
          '${result.written.length} file(s) written.');
    }
    for (final String note in result.skipped) {
      Logger.log('   Splash: $note');
    }
  }

  /// The file types the project declares, read once per build, with their
  /// problems and the moved-key warning said once rather than per target.
  DVProjectFileAssociations _fileAssociations(String root) {
    final DVProjectFileAssociations? known = _declaredFileAssociations;
    if (known != null) return known;
    final DVDartvelSection section = dvDartvelSection(root);
    final DVProjectFileAssociations declared = DVProjectFileAssociations.of(
      section.values,
    );
    for (final String line in <String>[
      ...section.problems,
      ...declared.problems,
      ...declared.warnings,
    ]) {
      Logger.log('⚠️  $line');
    }
    return _declaredFileAssociations = declared;
  }

  DVProjectFileAssociations? _declaredFileAssociations;

  /// Each deferred import's wasm modules by prefix, read once when Studio's
  /// code is separated (wasm_deferred.dart), for each page to name its
  /// modules. Null when they could not be told.
  Map<String, List<String>>? _wasmModules;

  void _writeAndroidFileAssociations(String root) {
    final File manifest = File(
      p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'),
    );
    if (!manifest.existsSync()) return;
    final DVProjectFileAssociations declared = _fileAssociations(root);
    final String before = manifest.readAsStringSync();
    final String after = dvAndroidFileAssociationsManifest(
      before,
      declared.associations,
    );
    if (after != before) manifest.writeAsStringSync(after);
    // Dartvel's own file, so it is written whole and removed with the
    // declaration rather than left as a class nothing starts.
    final File activity = File(p.join(root, dvAndroidOpenActivityPath));
    if (declared.isEmpty) {
      if (activity.existsSync()) activity.deleteSync();
      return;
    }
    activity.parent.createSync(recursive: true);
    activity.writeAsStringSync(dvAndroidOpenActivitySource());
    Logger.log(
      '   File types: ${declared.associations.length} registered to open and share into the app.',
    );
  }

  void _writeIosFileAssociations(String root) {
    final File plist = File(p.join(root, 'ios', 'Runner', 'Info.plist'));
    if (!plist.existsSync()) return;
    final DVProjectFileAssociations declared = _fileAssociations(root);
    final String before = plist.readAsStringSync();
    final String after = dvAppleFileAssociationsPlist(
      before,
      dvPackageName(root) ?? 'dartvel_app',
      declared.associations,
      ios: true,
    );
    if (after != before) plist.writeAsStringSync(after);
    if (!declared.isEmpty && dvAppleHasOwnDocumentTypes(after)) {
      Logger.log(
        '⚠️  ios/Runner/Info.plist already declares CFBundleDocumentTypes of its own, so '
        'dartvel.fileAssociations was not added beside them; those entries stay in charge.',
      );
    }
  }

  void _writeTizenFileAssociations(String root) {
    final File manifest = File(p.join(root, 'tizen', 'tizen-manifest.xml'));
    if (!manifest.existsSync()) return;
    final DVProjectFileAssociations declared = _fileAssociations(root);
    final String before = manifest.readAsStringSync();
    final String after = dvTizenFileAssociationsManifest(
      before,
      declared.associations,
    );
    if (after != before) manifest.writeAsStringSync(after);
  }

  void _writeAndroidKioskFiles(String root) {
    final DVAndroidKiosk kiosk = DVAndroidKiosk.of(root);
    final File manifest =
        File(p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (!manifest.existsSync()) {
      if (kiosk.ownsTheDevice) {
        Logger.log('⚠️  android/app/src/main/AndroidManifest.xml is not there, '
            'so the kiosk declaration reaches nothing.');
      }
      return;
    }

    final String before = manifest.readAsStringSync();
    final String after = dvAndroidKioskManifest(before, kiosk);
    if (after != before) manifest.writeAsStringSync(after);
    if (!kiosk.ownsTheDevice) return;

    // The receiver has to be in the application's own package, because that
    // is what `.DartvelDeviceAdminReceiver` in the manifest resolves to.
    final String? package = _androidPackage(root, before);
    if (package == null) {
      Logger.log('⚠️  Could not read the Android package name, so the kiosk '
          'device-admin receiver was not written.');
      return;
    }
    final String source = p.joinAll(<String>[
      root, 'android', 'app', 'src', 'main', 'java',
      ...package.split('.'),
      '$dvAndroidDeviceAdminClass.java',
    ]);
    final File receiver = File(source);
    receiver.parent.createSync(recursive: true);
    receiver.writeAsStringSync(dvAndroidDeviceAdminSource(package));
    final File policy = File(p.join(
        root, 'android', 'app', 'src', 'main', 'res', 'xml', 'dartvel_device_admin.xml'));
    policy.parent.createSync(recursive: true);
    policy.writeAsStringSync(dvAndroidDeviceAdminPolicy());
    Logger.log('   Kiosk: the application is the home screen, with a '
        'device-admin receiver for dpm set-device-owner.');
  }

  /// The kiosk blocks an android build wrote, out of the manifest a target
  /// that leaves the kiosk out shares with it. [reason] is said when the
  /// project declares a kiosk.
  void _stripAndroidKiosk(String root, String label, String reason) {
    final File manifest =
        File(p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (!manifest.existsSync()) return;
    final String before = manifest.readAsStringSync();
    final String after =
        dvAndroidKioskManifest(before, const DVAndroidKiosk(enabled: false));
    if (after != before) manifest.writeAsStringSync(after);
    if (DVAndroidKiosk.of(root).ownsTheDevice) {
      Logger.log('[i] dartvel.kiosk is not in the $label build: $reason');
    }
  }

  /// The home-widget blocks an android build wrote, out of the manifest a
  /// target that leaves home widgets out shares with it.
  void _stripAndroidHomeWidgets(String root, String label, String reason) {
    final File manifest =
        File(p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (!manifest.existsSync()) return;
    final String before = manifest.readAsStringSync();
    final String after =
        dvAndroidHomeWidgetManifest(before, const <DVHomeWidgetSpec>[]);
    if (after != before) manifest.writeAsStringSync(after);
    if (ClientGenerator.homeWidgetsIn(root).isNotEmpty) {
      Logger.log('[i] Home widgets are not in the $label build: $reason');
    }
  }

  /// A provider, its metadata and its layout for every `@DVHomeWidget`.
  ///
  /// The Dart half generates the page and the route. Without this the
  /// annotation says "home widget" and Android is never told the application
  /// has one, so there is nothing to put on a home screen.
  void _writeAndroidHomeWidgets(String root) {
    final List<DVHomeWidgetSpec> widgets = ClientGenerator.homeWidgetsIn(root);
    final File manifest =
        File(p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (!manifest.existsSync()) {
      if (widgets.isNotEmpty) {
        Logger.log('⚠️  android/app/src/main/AndroidManifest.xml is not there, '
            'so the home widgets reach nothing.');
      }
      return;
    }

    final String before = manifest.readAsStringSync();
    final String after = dvAndroidHomeWidgetManifest(before, widgets);
    if (after != before) manifest.writeAsStringSync(after);
    if (widgets.isEmpty) return;

    final String? package = _androidPackage(root, before);
    if (package == null) {
      Logger.log('⚠️  Could not read the Android package name, so the home '
          'widget providers were not written.');
      return;
    }

    for (final DVHomeWidgetSpec widget in widgets) {
      final String resource = dvAndroidWidgetResource(widget.id);
      File(p.joinAll(<String>[
        root, 'android', 'app', 'src', 'main', 'java',
        ...package.split('.'),
        '${widget.name}Provider.java',
      ]))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
            dvAndroidHomeWidgetProviderSource(package, widget));
      File(p.join(root, 'android', 'app', 'src', 'main', 'res', 'xml',
          '$resource.xml'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(dvAndroidHomeWidgetMetadata(widget));
      File(p.join(root, 'android', 'app', 'src', 'main', 'res', 'layout',
          '$resource.xml'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(dvAndroidHomeWidgetLayout(widget));
    }

    // The application's half of what a widget shows. Without it a provider
    // draws the widget's own name for ever -- which looks like a working
    // widget, and is why nothing about it would be reported.
    File(p.joinAll(<String>[root, ...dvAndroidWidgetPublisherPath.split('/')]))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(dvAndroidWidgetPublisherSource(package, widgets));
    Logger.log('   Home widgets: ${widgets.length} provider(s) the launcher '
        'can offer, each opening the page it was generated for.');
  }

  /// The WidgetKit extension for every `@DVHomeWidget`, and the Xcode target
  /// that builds it.
  ///
  /// The Dart half generates the page and the route, and that was all iOS and
  /// macOS had: a page at `/widgets/<id>` and a row in a support table, which
  /// is a home widget nobody can put on a home screen. What the platform
  /// needs is a separate bundle -- its own sources, Info.plist and
  /// entitlements -- and a target in the Xcode project to build it, none of
  /// which can be added while the application is running.
  void _writeAppleHomeWidgets(String root, String platform) {
    final List<DVHomeWidgetSpec> widgets = ClientGenerator.homeWidgetsIn(root);
    final File project = File(p.join(
        root, platform, 'Runner.xcodeproj', 'project.pbxproj'));
    if (!project.existsSync()) {
      if (widgets.isNotEmpty) {
        Logger.log('⚠️  $platform/Runner.xcodeproj is not there, so the home '
            'widgets reach nothing.');
      }
      return;
    }

    final String before = project.readAsStringSync();
    final String? bundleId = _appleBundleId(before);
    if (bundleId == null) {
      if (widgets.isNotEmpty) {
        Logger.log('⚠️  Could not read the bundle identifier out of '
            '$platform/Runner.xcodeproj, so the widget extension was not '
            'added. An extension has to be identified under the '
            'application it ships inside.');
      }
      return;
    }

    final Directory extension =
        Directory(p.join(root, platform, dvAppleWidgetExtensionName));
    final String group = dvAppleAppGroup(bundleId);
    final bool has = widgets.isNotEmpty;

    if (has) {
      extension.createSync(recursive: true);
      File(p.join(extension.path, '$dvAppleWidgetExtensionName.swift'))
          .writeAsStringSync(dvAppleHomeWidgetSource(widgets));
      File(p.join(extension.path, 'Info.plist'))
          .writeAsStringSync(dvAppleHomeWidgetInfoPlist());
      File(p.join(extension.path, '$dvAppleWidgetExtensionName.entitlements'))
          .writeAsStringSync(dvAppleHomeWidgetEntitlements(group));
      File(p.join(extension.path, dvAppleWidgetXcconfigFile))
          .writeAsStringSync(dvAppleWidgetXcconfig(platform));
    }

    // The application's own half of the group. Without it the app writes to
    // its own container and the widget -- correctly entitled, correctly
    // signed -- reads an empty one and shows its placeholder forever.
    final String entitlementsPath = platform == 'ios'
        ? p.join('Runner', 'Runner.entitlements')
        : p.join('Runner', 'DebugProfile.entitlements');
    final File appEntitlements =
        File(p.join(root, platform, entitlementsPath));
    if (has) {
      appEntitlements.parent.createSync(recursive: true);
      appEntitlements.writeAsStringSync(dvAppleAppEntitlements(
          appEntitlements.existsSync()
              ? appEntitlements.readAsStringSync()
              : '',
          group));
      // macOS signs Release with its own file, and a widget that works in
      // debug and not in release is the worst shape this could take.
      final File release =
          File(p.join(root, platform, 'Runner', 'Release.entitlements'));
      if (platform == 'macos' && release.existsSync()) {
        release.writeAsStringSync(
            dvAppleAppEntitlements(release.readAsStringSync(), group));
      }
    }

    // The shim that lets a publish redraw the widget now rather than at the
    // next timeline, which the generated provider sets fifteen minutes out.
    // Written beside AppDelegate.swift because it belongs to the
    // application, not to the extension: WidgetCenter reloads a widget from
    // the containing app, and it is Swift-only, so Dart has nothing to
    // message without a class of its own compiled in here.
    final File reload =
        File(p.join(root, platform, 'Runner', dvAppleWidgetReloadFileName));
    if (has) {
      reload.parent.createSync(recursive: true);
      reload.writeAsStringSync(dvAppleWidgetReloadSource());
    } else if (reload.existsSync()) {
      // Taken away with the widgets. A Swift file left behind after its
      // build-file entry went is one Xcode does not compile and does not
      // mention, sitting in the project folder for ever.
      reload.deleteSync();
    }

    String after = dvApplePbxprojWithWidgets(before,
        hasWidgets: has, bundleId: bundleId, platform: platform);
    after = dvApplePbxprojWithAppEntitlements(after,
        hasWidgets: has && platform == 'ios', path: entitlementsPath);
    after = dvApplePbxprojWithWidgetReload(after,
        hasWidgets: has, platform: platform);
    if (after != before) project.writeAsStringSync(after);

    if (!has) return;
    Logger.log('   Home widgets: a WidgetKit extension with '
        '${widgets.length} widget(s), embedded in the application and '
        'sharing its App Group.');
  }


  /// The generated UIDropInteraction/UIDragInteraction bridge
  /// (`DartvelDragDrop.swift`), written into Runner and added to its target
  /// for every iOS build, like the platform shim: the capability list claims
  /// the dragDrop bindings on iOS.
  void _writeIosDragDrop(String root) {
    final project = File(p.join(root, 'ios', 'Runner.xcodeproj', 'project.pbxproj'));
    if (!project.existsSync()) return;
    final bridge = File(p.join(root, 'ios', 'Runner', dvIosDragDropFileName));
    bridge.parent.createSync(recursive: true);
    bridge.writeAsStringSync(dvIosDragDropSource());
    final before = project.readAsStringSync();
    final after = dvIosPbxprojWithDragDrop(before);
    if (after != before) project.writeAsStringSync(after);
  }

  /// The Swift shim behind the iOS `DV.Platform` bindings that need UIKit,
  /// delegates or completion blocks, compiled into the Runner target; and
  /// `dartvel.ios.permissions` into Info.plist as usage descriptions.
  ///
  /// Written for every iOS build, like the deep link capture, because the
  /// capability list claims these bindings on iOS. A build without the shim
  /// leaves them unregistered and `DVIosBindings.lastFailure` says why.
  void _writeIosPlatformShim(String root) {
    final File project =
        File(p.join(root, 'ios', 'Runner.xcodeproj', 'project.pbxproj'));
    if (!project.existsSync()) {
      Logger.log('⚠️  ios/Runner.xcodeproj is not there, so the DV.Platform '
          'shim was not compiled in; share, location, the pickers and the '
          'rest of the iOS device bindings stay unregistered.');
      return;
    }
    final Map<Object?, Object?> section = _dartvelSection(root);
    final bool enabled = dvIosPlatformShimEnabled(section);
    final File shim = File(p.join(root, 'ios', 'Runner', dvIosPlatformShimFileName));
    if (enabled) {
      shim.parent.createSync(recursive: true);
      final String source = dvIosPlatformShimSource();
      if (!shim.existsSync() || shim.readAsStringSync() != source) {
        shim.writeAsStringSync(source);
      }
    } else if (shim.existsSync()) {
      shim.deleteSync();
    }
    final String before = project.readAsStringSync();
    final String after = dvIosPbxprojWithPlatformShim(before, include: enabled);
    if (after != before) project.writeAsStringSync(after);
    if (!enabled) {
      Logger.log('   iOS DV.Platform shim not compiled in: it is opt-in with '
          'dartvel.ios.platformShim: true until it has been built on a Mac.');
    }

    final Map<String, String> requested = dvIosRequestedPermissions(section);
    // What the code implies (the calendar, for DV.Platform.calendar.add),
    // unless the project already names it with its own sentence.
    for (final String name in dvIosCodePermissions(_libSources(root))) {
      requested.putIfAbsent(name, () => dvIosDefaultUsageSentence(name));
    }
    final List<String> unknown = dvIosUnknownPermissions(requested.keys);
    if (unknown.isNotEmpty) {
      Logger.log('⚠️  dartvel.ios.permissions names ${unknown.join(', ')}, '
          'which Dartvel has no iOS permission for. The names it knows are '
          '${dvIosPermissions.keys.toList()..sort()}.');
    }
    final List<String> android = dvAndroidRequestedPermissions(section);
    final List<String> missing = <String>[
      for (final String name in android)
        if (!requested.containsKey(name) && (dvIosUsageKeysFor(name)?.isNotEmpty ?? false)) name,
    ];
    if (missing.isNotEmpty) {
      Logger.log('   dartvel.android.permissions asks for ${missing.join(', ')} '
          'and dartvel.ios.permissions does not. On iOS a request for them '
          'is refused before any dialog, because iOS terminates an app that '
          'asks without the Info.plist key.');
    }
    final File plist = File(p.join(root, 'ios', 'Runner', 'Info.plist'));
    if (plist.existsSync()) {
      final List<String> skipped = <String>[];
      final String plistBefore = plist.readAsStringSync();
      final String plistAfter = dvWithIosPermissionsBlock(
          plistBefore, dvIosUsageDescriptionEntries(requested), skipped: skipped);
      if (plistAfter != plistBefore) plist.writeAsStringSync(plistAfter);
      for (final String key in skipped) {
        Logger.log('   dartvel.ios.permissions: $key is already in your '
            'Info.plist, so yours is kept.');
      }
    }
    if (requested.isNotEmpty) {
      Logger.log('   iOS permissions declared: ${requested.keys.join(', ')}.');
    }
  }

  /// The capture that gives iOS a link to hand back.
  ///
  /// Written for every iOS build rather than only for projects with home
  /// widgets, because the capability list claims `deepLinks.initial` on iOS
  /// unconditionally. A binding that is registered and always answers null,
  /// on a launch that really did carry a URL, is exactly the drift the
  /// capability files warn about -- the set says the binding exists and the
  /// application behaves as though no link ever arrives.
  void _writeIosDeepLinks(String root) {
    final File delegate =
        File(p.join(root, 'ios', 'Runner', 'AppDelegate.swift'));
    if (!delegate.existsSync()) {
      Logger.log('⚠️  ios/Runner/AppDelegate.swift is not there, so a link '
          'this application is launched with reaches nothing.');
      return;
    }
    final String before = delegate.readAsStringSync();
    final String after = dvIosAppDelegate(before, enabled: true, files: !_fileAssociations(root).isEmpty);
    if (after == before) return;
    if (!after.contains(dvIosLaunchUrlKey)) {
      // The delegate has been rewritten into something this does not
      // recognise. Saying so is the whole value here: the alternative is a
      // widget whose tap opens the home screen and a developer with nothing
      // to read.
      Logger.log('⚠️  ios/Runner/AppDelegate.swift has been rewritten, so '
          'the launch capture was not added. A link the application is '
          'launched with will not reach DV.Platform.deepLinks.');
      return;
    }
    delegate.writeAsStringSync(after);
  }
  /// The bundle identifier the application is built under.
  ///
  /// The test target's is the same string with a suffix, and taking that one
  /// would identify the extension under a bundle that does not ship.
  String? _appleBundleId(String pbxproj) {
    for (final RegExpMatch match
        in RegExp(r'PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);')
            .allMatches(pbxproj)) {
      final String value = match.group(1)!.trim().replaceAll('"', '');
      if (value.contains('RunnerTests') || value.contains('.Tests')) continue;
      if (value.contains(r'$(')) continue;
      return value;
    }
    return null;
  }

  /// The application id Gradle builds under.
  ///
  /// From build.gradle rather than the manifest: a Flutter manifest has no
  /// package attribute any more, and reading the one that is not there is
  /// how the receiver ends up in a package nothing resolves.
  String? _androidPackage(String root, String manifest) {
    for (final String name in const <String>[
      'android/app/build.gradle.kts',
      'android/app/build.gradle',
    ]) {
      final File gradle = File(p.join(root, name));
      if (!gradle.existsSync()) continue;
      final RegExpMatch? found = RegExp(
              r'''applicationId\s*=?\s*["']([A-Za-z0-9_.]+)["']''')
          .firstMatch(gradle.readAsStringSync());
      if (found != null) return found.group(1);
    }
    // An older project that still declares it on the manifest.
    return RegExp(r'''package\s*=\s*["']([A-Za-z0-9_.]+)["']''')
        .firstMatch(manifest)
        ?.group(1);
  }

  /// `.well-known/assetlinks.json` and `apple-app-site-association` into the
  /// web build, from the route index.
  void _writeDeepLinkDocuments(String root, DVDeepLinkConfig? links) {
    final String web = p.join(root, 'build', 'web');
    if (!Directory(web).existsSync()) return;
    final int written = dvWriteDeepLinkFiles(
      webDir: web,
      links: links,
      routes: _generatedRoutes(root),
      guarded: dvGuardedRoutes(_routerSource(root)).toSet(),
    );
    if (written > 0) {
      Logger.log('   Deep links: $written verification document(s) under '
          '.well-known for ${links!.domains.join(', ')}.');
    }
  }

  /// The App Links intent filter into the Android manifest.
  void _writeAndroidDeepLinks(String root, DVDeepLinkConfig? links) {
    final File manifest = File(
        p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (!manifest.existsSync()) return;
    final String before = manifest.readAsStringSync();
    final String after = dvAndroidDeepLinkManifest(
      before,
      links,
      paths: links == null
          ? const <String>[]
          : links.paths(
              routes: _generatedRoutes(root),
              guarded: dvGuardedRoutes(_routerSource(root)).toSet(),
            ),
    );
    if (after != before) manifest.writeAsStringSync(after);
  }

  /// The associated domains into the iOS entitlements, and the entitlements
  /// into the build settings: a domain in a file nothing signs with is one
  /// iOS never checks.
  void _writeIosAssociatedDomains(String root, DVDeepLinkConfig? links) {
    final String path = p.join('Runner', 'Runner.entitlements');
    final File entitlements = File(p.join(root, 'ios', path));
    final bool wanted = links != null &&
        links.domains.isNotEmpty &&
        links.iosAppId != null;
    if (!wanted && !entitlements.existsSync()) return;
    final String before = entitlements.existsSync()
        ? entitlements.readAsStringSync()
        : dvEmptyEntitlements;
    final String after = dvIosAssociatedDomains(before, links);
    if (after != before || !entitlements.existsSync()) {
      entitlements.parent.createSync(recursive: true);
      entitlements.writeAsStringSync(after);
    }
    if (!wanted) return;
    final File project =
        File(p.join(root, 'ios', 'Runner.xcodeproj', 'project.pbxproj'));
    if (!project.existsSync()) return;
    final String pbxproj = project.readAsStringSync();
    final String signed = dvApplePbxprojWithAppEntitlements(
      pbxproj,
      hasWidgets: true,
      path: path,
    );
    if (signed != pbxproj) project.writeAsStringSync(signed);
  }

  /// The document and URL types into the macOS runner's Info.plist.
  void _writeMacosDesktopEntries(String root) {
    final DVDesktopWrite result = dvWriteMacosDesktopEntries(root);
    for (final String problem in result.problems) {
      Logger.log('⚠️  $problem');
    }
    if (result.written.isNotEmpty) Logger.log('   Wrote ${result.written.join(', ')}.');
  }

  /// The registry script for file associations and app links, beside the
  /// Windows binary. Only an installer or the person may write those keys.
  void _writeWindowsDesktopFiles(String root) {
    final String bundle = '$root/build/windows/x64/runner/Release';
    if (!Directory(bundle).existsSync()) return;
    final DVDesktopWrite result = dvWriteWindowsDesktopFiles(root, bundle);
    for (final String problem in result.problems) {
      Logger.log('⚠️  $problem');
    }
    if (result.written.isNotEmpty) Logger.log('   Wrote ${result.written.join(', ')} under the bundle.');
  }

  String _hostArchitecture() {
    final version = Platform.version;
    if (version.contains('arm64') || version.contains('aarch64')) return 'arm64';
    return 'x64';
  }

  void _copyDirectory(Directory from, Directory to) {
    to.createSync(recursive: true);
    for (final entity in from.listSync()) {
      final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (entity is Directory) {
        _copyDirectory(entity, Directory('${to.path}/$name'));
      } else if (entity is File) {
        entity.copySync('${to.path}/$name');
      }
    }
  }

  /// Writes `dartvel.app.id` into [platform]'s native folder, whatever its
  /// template or an earlier build put there. Refused ids never get here:
  /// [dvAppIdRefusal] stopped the build before generation.
  void _applyAppId(String platform) {
    final String? id = dvResolveAppId(_projectRoot).id;
    if (id == null || dvAppIdRefusal(_projectRoot, platform) != null) return;
    final List<String> changed =
        dvApplyAppId(root: _projectRoot, platform: platform, id: id);
    if (changed.isNotEmpty) {
      Logger.log('   Application id ${dvPlatformAppId(id, platform)} written to '
          '${changed.join(', ')}.');
    }
  }

  Future<DVBuildTargetResult> _buildEmbedded(
    String platform,
    String buildMode, {
    String? format,
    String? deviceProfile,
    bool simulator = false,
    required String arch,
    String? target,
    Duration? timeout,
  }) async {
    final label =
        format == null || format == 'bundle' ? platform : '$platform ($format)';
    Logger.log('');
    Logger.log('🔨 Building for $label...');

    final plan = resolveEmbeddedBuildPlan(
      platform: platform,
      buildMode: buildMode,
      arch: arch,
      deviceProfile: deviceProfile,
      simulator: simulator,
      target: target,
      // The project being built. The Fuchsia embedder takes a package path
      // rather than a name, because it builds apps from outside its workspace.
      appPath: _projectRoot,
    );
    if (plan == null) {
      Logger.log('❌ Unsupported embedded platform: $platform');
      return DVBuildTargetResult.failed;
    }

    if (!await _isExecutableAvailable(plan.executable)) {
      Logger.log(
        p.isAbsolute(plan.executable)
            ? '⚠️  ${plan.executable} does not exist. '
                'Install the $platform embedder to build this target. Skipping...'
            : '⚠️  ${plan.executable} not found on PATH. '
                'Install the $platform embedder to build this target. Skipping...',
      );
      return DVBuildTargetResult.skipped;
    }

    // Before anything is generated: the embedder is installed, and the
    // question left is whether the Dart it carries can build this project.
    //
    // When it cannot, pub refuses to solve inside the scaffold that has just
    // been written, Dartvel deletes the half-written directory, and the
    // build reports that it could not generate a scaffold -- a true message
    // about the wrong thing. The toolchain rule says such a target skips
    // cleanly with a clear message, and this is the wall that is not the
    // toolchain being absent: it is present, and it is too old.
    final String? tooOld = await _embedderBelowFloor(platform, plan);
    if (tooOld != null) {
      Logger.log('⚠️  $tooOld');
      return DVBuildTargetResult.skipped;
    }

    // These embedders refuse a project with no platform directory. That
    // directory is generated output, so Dartvel generates it rather than
    // failing with the vendor's "not configured" message and a manual step.
    final scaffoldDir = plan.scaffoldDirectory;
    if (scaffoldDir != null &&
        !Directory(p.join(_projectRoot, scaffoldDir)).existsSync()) {
      Logger.log('   No $scaffoldDir/ scaffold; generating it...');
      // Started the same way as the build below, with [_buildEnvironment]: an
      // embedder auto-installed moments ago lives on a PATH this process was
      // not started with, so a plain run would not find the executable the
      // availability check just resolved.
      // The vendor `create` writes a counter-app test/widget_test.dart and
      // more besides the platform folder; those are removed after, also when
      // it fails.
      final StringBuffer scaffoldSaid = StringBuffer();
      int? scaffoldCode;
      await dvGeneratePlatformScaffold(
        root: _projectRoot,
        directory: scaffoldDir,
        create: () async {
          final scaffold = await Process.start(
            plan.executable,
            plan.scaffoldArguments,
            workingDirectory: _projectRoot,
            runInShell: true,
            environment: _buildEnvironment,
          );
          // Kept for the same reason as the build's own output below: the
          // vendor's `create` runs pub inside the scaffold it just wrote, and
          // when that refuses on the SDK the message is the only thing that says
          // which wall was hit.
          void keepScaffold(List<int> data) {
            if (scaffoldSaid.length > 64 * 1024) return;
            scaffoldSaid.write(utf8.decode(data, allowMalformed: true));
          }

          scaffold.stdout.listen((data) {
            stdout.add(data);
            keepScaffold(data);
          });
          scaffold.stderr.listen((data) {
            stderr.add(data);
            keepScaffold(data);
          });
          // Scaffold generation shells out to the vendor CLI, which is exactly
          // the kind of process that has hung before. Bounded at a share of the
          // build's allowance: generating a platform directory is quick, and one
          // that is not quick is stuck.
          scaffoldCode = await _awaitBuild(
            scaffold,
            timeout: timeout == null
                ? null
                : Duration(minutes: (timeout.inMinutes ~/ 3).clamp(1, 10)),
            description: 'generating the $scaffoldDir/ scaffold',
          );
          return scaffoldCode ?? -1;
        },
      );
      if (scaffoldCode == null) return DVBuildTargetResult.failed;
      final generated = Directory(p.join(_projectRoot, scaffoldDir));
      if (scaffoldCode != 0 || !generated.existsSync()) {
        // A vendor `create` that fails partway still leaves the directory
        // behind. Left in place it would satisfy the check above on the next
        // run, so the build would proceed against a half-written scaffold and
        // fail somewhere less obvious.
        if (generated.existsSync()) {
          generated.deleteSync(recursive: true);
          Logger.log('   Removed the partial $scaffoldDir/ scaffold.');
        }
        final String? refused = dvSdkFloorRefusal(
          target: platform,
          output: scaffoldSaid.toString(),
        );
        if (refused != null) {
          // Not a scaffold that could not be written -- one that was written
          // and then refused by the embedder's own pub. Reporting the first
          // is a true message about the wrong thing, and it sent people
          // looking for a fault in the project.
          Logger.log('⚠️  $refused');
          return DVBuildTargetResult.skipped;
        }
        Logger.log('❌ Could not generate the $scaffoldDir/ scaffold.');
        return DVBuildTargetResult.failed;
      }
      Logger.log('   Generated $scaffoldDir/.');
    }

    _applyAppId(platform);

    // After the scaffold exists and before the embedder packages it: Tizen
    // reads the app controls from tizen-manifest.xml.
    if (platform == 'tizen') _writeTizenFileAssociations(_projectRoot);
    // The app's icon where each embedder reads it, over the vendor's placeholder.
    final List<String> icons = dvWriteEmbeddedIcons(_projectRoot, platform, deviceProfile: deviceProfile);
    if (icons.isNotEmpty) Logger.log('   App icon for $platform: ${icons.length} file(s) written.');

    final proc = await Process.start(
      plan.executable,
      plan.arguments,
      workingDirectory: _projectRoot,
      runInShell: true,
      environment: _environmentFor(plan),
    );
    // Passed through and kept. Kept because the reason a build failed is
    // sometimes in it and nowhere else: an embedder with no CLI to ask for
    // its version says so through its own pub, mid-build, and that message
    // is the difference between a target that is broken and one that cannot
    // be built here at all. Bounded, because a build can print a great deal
    // and only the tail carries the refusal.
    final StringBuffer said = StringBuffer();
    void keep(List<int> data) {
      if (said.length > 64 * 1024) return;
      said.write(utf8.decode(data, allowMalformed: true));
    }

    proc.stdout.listen((data) {
      stdout.add(data);
      keep(data);
    });
    proc.stderr.listen((data) {
      stderr.add(data);
      keep(data);
    });
    final exitCode = await _awaitBuild(
      proc,
      timeout: timeout,
      description: '$label build',
    );
    if (exitCode == null) return DVBuildTargetResult.failed;

    if (exitCode != 0) {
      // The toolchain refusing this project for a stated reason is a skip,
      // not a failure. Its own pub said the Dart it has cannot solve against
      // Dartvel's floor, which is the same wall the version probe catches
      // for the embedders that have a CLI to ask.
      final String? refused = dvSdkFloorRefusal(
        target: platform,
        output: said.toString(),
      );
      if (refused != null) {
        Logger.log('⚠️  $refused');
        return DVBuildTargetResult.skipped;
      }
      Logger.log('❌ $label build failed');
      return DVBuildTargetResult.failed;
    }
    Logger.log('✅ $platform bundle build successful');

    // Distribution-image packaging is a separate step. Dartvel does not bundle
    // a system-imaging toolchain, so report honestly instead of emitting a fake
    // artifact.
    if (format == 'iso' || format == 'img') {
      Logger.log(
        '⚠️  DV-ELINUX-IMG: $platform $format packaging requires the configured '
        'Sony eLinux image toolchain, which is not available in this '
        'environment. Bundle built; image assembly skipped.',
      );
      return DVBuildTargetResult.skipped;
    }
    return DVBuildTargetResult.succeeded;
  }

  /// Write the PWA manifest into a finished web build.
  ///
  /// `dartvel.pwa.enabled` was read out of pubspec.yaml and emitted as a
  /// generated constant for a long time with nothing consuming it. This is
  /// what consumes it.
  ///
  /// Installability problems are printed rather than failing the build: a
  /// manifest no browser will install is still a web app that runs, and a
  /// build that refuses to finish over an icon size would be worse than the
  /// warning.
  /// DV-SECRETS-001, before anything is generated or compiled.
  ///
  /// A secret compiled into a client bundle ships to every visitor, and the
  /// point of compiling both ends from one project is that this can be a
  /// build error rather than a code-review habit.
  ///
  /// Client-reachable means lib/ minus the backend directory. It is an
  /// approximation -- a value routed through an indirection this cannot
  /// follow is a false negative -- which is why the structural guarantee is
  /// elsewhere: only PUBLIC_ values reach the generated env.g.dart at all.
  /// The env files the generator will read, so the check covers exactly what
  /// would be compiled in rather than a guess at where it lives.
  List<String> _envFileNames(String root) {
    final configured = _dartvelSection(root)['envFiles'];
    if (configured is! List) return const <String>['.env', '.env.local'];
    return <String>[
      for (final entry in configured) '$entry',
    ];
  }

  void _checkSecrets(String root) {
    final File pubspec = File(p.join(root, 'pubspec.yaml'));
    if (!pubspec.existsSync()) return;

    final declared = dvParseSecretDeclarations(pubspec.readAsStringSync());
    if (declared.isEmpty) return;

    final problems = dvValidateDeclarations(declared);
    if (problems.isNotEmpty) {
      for (final problem in problems) {
        Logger.error('   $problem');
      }
      Logger.log('❌ dartvel.secrets is not valid');
      exit(1);
    }

    // Before the source scan, because this one does not depend on anybody
    // writing a DV.Secrets call: the prefix alone puts a value in the bundle.
    final envProblems = <DVSecretFinding>[];
    for (final envFile in _envFileNames(root)) {
      final file = File(p.join(root, envFile));
      if (!file.existsSync()) continue;
      envProblems.addAll(dvAnalysePublicEnvironment(
        declared: declared,
        file: envFile,
        contents: file.readAsStringSync(),
      ));
    }
    if (envProblems.isNotEmpty) {
      for (final finding in envProblems) {
        Logger.error('   $finding');
      }
      Logger.log('❌ ${envProblems.length} secret problem(s)');
      exit(1);
    }

    final backendDir = '${_dartvelSection(root)['backendDir'] ?? 'lib/backend'}';
    final lib = Directory(p.join(root, 'lib'));
    if (!lib.existsSync()) return;

    final clientFiles = <String, String>{};
    final backendFiles = <String, String>{};
    for (final entity in lib.listSync(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final rel = p.relative(entity.path, from: root).replaceAll('\\', '/');
      // The generated client is written from the sources already checked.
      if (rel.contains('/dartvel_client/')) continue;
      // The backend is where a backend-scoped secret belongs, so it is not
      // checked for scope -- only for a name nothing declares, which is where
      // a typo hides until production.
      if (rel.startsWith(backendDir)) {
        backendFiles[rel] = entity.readAsStringSync();
        continue;
      }
      clientFiles[rel] = entity.readAsStringSync();
    }

    final findings = dvAnalyseSecrets(
      declared: declared,
      clientFiles: clientFiles,
      backendFiles: backendFiles,
    );
    if (findings.isEmpty) return;

    for (final finding in findings) {
      Logger.error('   $finding');
    }
    Logger.log('❌ ${findings.length} secret problem(s)');
    exit(1);
  }

  /// Each declared type's icon, where the manifest's file_handlers say it is.
  void _writeFileTypeIcons(String root) {
    for (final DVFileAssociation association in _fileAssociations(
      root,
    ).associations) {
      final String? name = dvFileTypeIconName(association);
      if (name == null) continue;
      final File icon = File(p.join(root, association.icon!));
      if (!icon.existsSync()) {
        Logger.log(
          '   ⚠ dartvel.fileAssociations names the icon ${association.icon}, which is not in the project.',
        );
        continue;
      }
      final File target = File(
        p.join(root, 'build', 'web', dvWebFileTypeIconDirectory, name),
      );
      target.parent.createSync(recursive: true);
      icon.copySync(target.path);
    }
  }

  Future<void> _writePwaManifest(String root) async {
    final pwa = _dartvelSection(root)['pwa'];
    final settings = pwa is Map ? pwa : const <Object?, Object?>{};
    // Web push rides the service worker, so a project that declares it and
    // switches the worker off would build cleanly and never receive a push.
    final DVWebPushConfig? webPush = _webPushConfig(root);
    if (webPush != null &&
        (settings['enabled'] == false || settings['serviceWorker'] == false)) {
      Logger.log('❌ dartvel.push.web needs the service worker, and '
          'dartvel.pwa switches it off. Remove dartvel.push.web or turn the '
          'worker back on.');
      exit(1);
    }
    // The brand is written whether or not the PWA is: the tab icon, the page
    // title and the description are the site's, never Flutter's template.
    final DVWebBrand brand = dvWebBrand(_dartvelSection(root), _packageName(root) ?? 'Dartvel App');
    _writeWebBranding(root, settings, brand);
    if (settings['enabled'] == false) return;

    final name = brand.name;
    final result = dvPwaWrite(
      webBuildDir: p.join(root, 'build', 'web'),
      manifest: dvPwaManifest(
        name: name,
        shortName: brand.shortName,
        display: '${settings['display'] ?? 'standalone'}',
        themeColor: brand.themeColor,
        backgroundColor: brand.backgroundColor,
        description: brand.description,
        fileHandlers: dvWebFileHandlers(_fileAssociations(root).associations),
        shortcuts: _pwaShortcuts(root),
      ),
    );

    if (!result.wrote) {
      Logger.log('   PWA manifest not written: ${result.problems.join(' ')}');
      return;
    }
    Logger.log('   PWA manifest written for "$name"'
        '${result.linked ? ' and linked from index.html' : ''}.');
    for (final problem in result.problems) {
      Logger.log('   ⚠ $problem');
    }

    _writeFileTypeIcons(root);
    await _writeServiceWorker(root, settings: settings);
  }

  /// The hreflang set for [route], and its x-default, when the site is built
  /// for more than one language and has a siteUrl to build them on.
  ///
  /// Empty otherwise: a single-language site declaring itself as one
  /// alternate of itself reads as a misconfiguration. The locale declaration
  /// itself is validated, fatally, where the root head is written.
  (Map<String, String>, String?) _alternatesFor(String root, String route) {
    final dartvel = _dartvelSection(root);
    final seo = dartvel['seo'];
    final settings = seo is Map ? seo : const <Object?, Object?>{};
    final String? siteUrl = settings['siteUrl'] as String?;
    final DVI18nLocales locales = DVI18nLocales.parse(dartvel);
    if (siteUrl == null || siteUrl.isEmpty || !locales.multilingual) {
      return (const <String, String>{}, null);
    }
    final Map<String, String> alternates = dvSeoAlternatesFor(
      siteUrl: siteUrl,
      route: route,
      locales: locales.locales,
      defaultLocale: locales.defaultLocale,
    );
    return (alternates, alternates[locales.defaultLocale]);
  }

  /// The site's own icons and page text in place of Flutter's template.
  ///
  /// The icon set (favicon, apple-touch-icon and the four manifest icons) is
  /// generated from the project's icon, or from a monogram of its name when it
  /// has none, so no build serves Flutter's logo; and the page's title,
  /// description and iOS app title stop being the package name and "A new
  /// Flutter project.".
  void _writeWebBranding(String root, Map<Object?, Object?> settings, DVWebBrand brand) {
    final Directory web = Directory(p.join(root, 'build', 'web'));
    if (!web.existsSync()) return;
    _writePwaIcons(root, settings, brand);
    final File index = File(p.join(web.path, 'index.html'));
    if (index.existsSync()) {
      final String before = index.readAsStringSync();
      final String after = dvBrandIndexHtml(before, brand, packageName: _packageName(root));
      if (after != before) index.writeAsStringSync(after);
    }
    // Only files a project committed: web/ is regenerated from Flutter's
    // template on every build, so untracked copies there are not the project's.
    final List<String> leftovers = dvTemplateIconsIn(Directory(p.join(root, 'web')))
        .where((String rel) => _isTracked(root, 'web/$rel'))
        .toList();
    if (leftovers.isNotEmpty) {
      Logger.log('   ⚠ web/ still holds Flutter\'s template icons (${leftovers.join(', ')}). '
          'The build replaces them in its output; delete them from web/ or set dartvel.pwa.icon.');
    }
  }

  /// Whether git tracks [rel] in the project at [root]; false when git is absent.
  bool _isTracked(String root, String rel) {
    try {
      final ProcessResult result = Process.runSync('git', <String>['ls-files', '--error-unmatch', rel], workingDirectory: root);
      return result.exitCode == 0;
    } on Object {
      return false;
    }
  }

  /// Generates the four icons the manifest names, from the project's icon.
  ///
  /// The manifest pointed at files nothing produced, and Chrome refuses to
  /// install without them, so every fresh project was uninstallable until
  /// someone exported four PNGs by hand. Skipped, and said, when the project
  /// has no icon; fatal when it names one that cannot be read, because that is
  /// a mistake the developer can fix in a minute and would otherwise ship.
  void _writePwaIcons(String root, Map<Object?, Object?> settings, DVWebBrand brand) {
    final File? source;
    try {
      source = dvPwaIconSource(root, settings);
    } on DVPngError catch (error) {
      Logger.error('   ${error.message}');
      Logger.log('❌ PWA icon');
      exit(1);
    }
    final DVRgbaImage art;
    final String from;
    if (source == null) {
      art = dvMonogramIcon(brand.name, accent: dvHexToArgb(brand.themeColor));
      from = 'a monogram of "${brand.name}"';
      Logger.log('   ⚠ No icon set: the site gets a monogram of its name. Add assets/icon.png '
          '(or set dartvel.pwa.icon) for its real icon.');
    } else {
      art = dvPngDecode(source.readAsBytesSync());
      from = dvIsDefaultIcon(source)
          ? 'the Dartvel logo (no icon set; dartvel.icon.image replaces it)'
          : p.relative(source.path, from: root);
    }
    try {
      final List<String> written = dvGenerateWebIcons(
        source: art,
        into: Directory(p.join(root, 'build', 'web')),
        background: dvHexToArgb(brand.backgroundColor),
        layers: dvIconLayers(root, 'web'),
      );
      Logger.log('   Web icons written from $from: ${written.length}.');
    } on DVPngError catch (error) {
      Logger.error('   ${error.message}');
      Logger.log('❌ PWA icon');
      exit(1);
    }
  }

  /// Replace Flutter's service worker with one that knows the routes.
  ///
  /// Flutter's own caches the app shell and nothing Dartvel knows about, so a
  /// Dartvel site had no offline page, no cached routes, and no control over
  /// what a stale worker serves after a deploy.
  Future<void> _writeServiceWorker(
    String root, {
    required Map<Object?, Object?> settings,
  }) async {
    if (settings['serviceWorker'] == false) return;

    final web = Directory(p.join(root, 'build', 'web'));
    if (!web.existsSync()) return;

    // The routes this build produces, which is what a Dartvel worker can
    // precache and Flutter's cannot know.
    //
    // Asked of the router, not of the output directory. Scanning build/web
    // for directories with an index.html read the result of work this runs
    // before -- the route pages are written later -- so a clean build found
    // nothing and precached the root alone, while a second build over the
    // first found last time's directories and reported four. CI builds clean
    // every time and shipped the broken worker every time; nobody building
    // locally ever saw it.
    //
    // Up to dartvel.pwa.precacheRoutes of them (25 by default): every route
    // is a download the reader pays for on the first visit.
    final routes = dvPrecacheRouteBudget(
        dvPrecacheRoutes(await _pagesToGenerate(root)), settings['precacheRoutes']);

    // The two pages the build used to write here are not written here. They
    // are routes now -- declared by the generator, drawn by
    // dartvel_flutter, prerendered with every other route below -- so the
    // worker redirects a navigation that failed to the offline one and the
    // static host's not-found document is a copy of the page the build
    // rendered.

    // The page this used to be. build/web is not emptied between builds, so a
    // file Dartvel wrote and no longer writes stays there and gets deployed:
    // the site would go on serving an offline page nothing references, from a
    // URL with an extension in it. Removed rather than left, because "the
    // build no longer produces this" and "the build produced this" look
    // identical on disk.
    final File legacyOffline = File(p.join(web.path, 'offline.html'));
    if (legacyOffline.existsSync()) legacyOffline.deleteSync();

    // Written over flutter_service_worker.js, which index.html already
    // registers: adding a second worker would leave two competing for the
    // same scope, and which one wins is not something to leave to chance.
    //
    // With each page's deferred part, because a page's code is only in its
    // part: one never opened while online is otherwise a load error offline.
    final List<String> parts = dvDeferredPartFiles(web);
    // With what the first frame waits for: the loader, the app's code, the
    // manifests and every font.
    final List<String> boot = dvServiceWorkerBootFiles(web);
    final String build = dvServiceWorkerBuildId();
    final File bootstrap = File(p.join(web.path, 'flutter_bootstrap.js'));
    final String? engine =
        bootstrap.existsSync()
        ? dvRendererSource(bootstrap.readAsStringSync())?.gstaticRevision
        : null;
    File(p.join(web.path, 'flutter_service_worker.js')).writeAsStringSync(
      dvServiceWorker(
        buildId: build,
        precache: <String>[...routes, ...boot, ...parts],
        // The engine whose CanvasKit comes from gstatic, so a release that
        // changes it drops the old revision's renderer from the cache.
        engineRevision: engine,
        // On unless the project says otherwise: a backend call made offline
        // is queued and replayed, which is the behaviour a PWA promises.
        backgroundSync: settings['backgroundSync'] != false,
        // dartvel.push.web: the push and notificationclick handlers. The one
        // worker serves web and web-server alike, so both get them.
        push: _webPushConfig(root) != null,
        // dartvel.timers: what a timer notification's buttons do.
        timers: dvTimersEnabled(_dartvelSection(root)),
        // Studio and the API are left to the browser: Studio is its own
        // application, and an API answer is not an asset to keep until the
        // next deploy.
        adminPath: _serviceWorkerAdminPath(root),
        apiBasePath: _serviceWorkerApiBase(root),
      ),
    );

    // And registered. Flutter's bootstrap only updates a registration that
    // already exists; without this the worker above is never installed.
    //
    // The page and the bootstrap ask for the app's code at ?v=<build>, which
    // is how the worker tells a page of this build from a page of the next
    // one: fresh HTML is never paired with this build's cached code.
    if (bootstrap.existsSync()) {
      bootstrap.writeAsStringSync(dvBootstrapRegisteringServiceWorker(
          dvVersionBootstrap(bootstrap.readAsStringSync(), build),
          build: build));
    }
    // index.html is versioned once the splash (which preloads main.dart.js)
    // has been written into it: _versionIndexHtml.
    _serviceWorkerBuild = build;

    Logger.log('   Service worker written: '
        '${routes.length} route(s), ${boot.length} boot file(s) and '
        '${parts.length} page part(s) precached; a failed navigation goes to '
        '$dvOfflineRoute/.');
  }

  /// The build id this run's service worker was written with, or null when
  /// it wrote none.
  String? _serviceWorkerBuild;

  /// index.html asking for the bootstrap and the app's code at
  /// ?v=<build>, after the splash and renderer hints are in it and before
  /// any page is made from it.
  /// `dartvel.platforms.web.document` into the shell. False, having said
  /// why, when a snippet would break the page.
  bool _writeDocumentSlots(String root) {
    final DVDocumentSlotsWrite written = dvWriteDocumentSlots(root, _dartvelSection(root));
    if (written.problems.isNotEmpty) {
      Logger.error('The HTML in dartvel.platforms.web.document would break the page:');
      for (final String problem in written.problems) {
        stderr.writeln('   $problem');
      }
      return false;
    }
    if (written.snippets > 0) {
      Logger.log('   Page edges: ${written.snippets} snippet(s) from dartvel.platforms.web.document on every page.');
    }
    for (final String key in dvLegacyPlatformKeys(_rawDartvelSection(root))) {
      Logger.log('   ℹ dartvel.$key still works; its new home is dartvel.platforms.$key.');
    }
    return true;
  }

  void _versionIndexHtml(String root) {
    final String? build = _serviceWorkerBuild;
    if (build == null) return;
    final File index = File(p.join(root, 'build', 'web', 'index.html'));
    if (index.existsSync()) {
      index.writeAsStringSync(dvVersionIndexHtml(index.readAsStringSync(), build));
    }
  }

  /// `dartvel_sw_assets.json`: every file of the finished web build by
  /// content hash, so the next release's worker copies what did not change
  /// instead of downloading it. Written last, after minifying, so the hashes
  /// are of the bytes that ship.
  void _writeServiceWorkerAssets(String root) {
    final pwa = _dartvelSection(root)['pwa'];
    final settings = pwa is Map ? pwa : const <Object?, Object?>{};
    if (settings['enabled'] == false || settings['serviceWorker'] == false) return;
    final Directory web = Directory(p.join(root, 'build', 'web'));
    if (!File(p.join(web.path, 'flutter_service_worker.js')).existsSync()) return;
    final Map<String, String> assets = dvServiceWorkerAssets(web);
    File(p.join(web.path, dvServiceWorkerAssetsFile)).writeAsStringSync(jsonEncode(assets));
    Logger.log('   Service worker asset list: ${assets.length} file(s) by content hash.');
  }

  /// Asks Gradle for the native debug symbols zip, when the project declares
  /// `dartvel.crashes.symbols` and crash reporting is on in release.
  void _writeAndroidSymbolsRequest(String root) {
    bool include = false;
    try {
      final DVCrashConfig crashes = dvSymbolsProject(root).crashes;
      include = crashes.symbolsUrl != null &&
          crashes.enabledIn(DVCrashBuildMode.release);
    } on ArgumentError {
      // The build reads dartvel.crashes strictly where it is used; a bad
      // declaration is reported there, not here.
    }
    for (final (String name, bool kotlinScript) in const <(String, bool)>[
      ('android/app/build.gradle.kts', true),
      ('android/app/build.gradle', false),
    ]) {
      final File gradle = File(p.join(root, name));
      if (!gradle.existsSync()) continue;
      final String before = gradle.readAsStringSync();
      final String after = dvAndroidGradleWithNativeSymbols(before,
          include: include, kotlinScript: kotlinScript);
      if (after != before) gradle.writeAsStringSync(after);
      return;
    }
  }

  /// Gathers the release build's symbols into `build/symbols/<release>`, and
  /// uploads them when asked to. False only when an upload that was asked for
  /// failed: a build that cannot publish its symbols has produced a release
  /// whose crashes will be unreadable, and saying so loudly beats a green
  /// build.
  Future<bool> _collectAndroidSymbols(String root, DateTime builtSince) async {
    final DVSymbolsCollection result;
    try {
      result = dvCollectProjectSymbols(root, builtSince: builtSince);
    } on Object catch (error) {
      Logger.log('⚠️  Could not collect symbols for crash reports: $error');
      return true;
    }
    for (final String warning in result.warnings) {
      Logger.log('⚠️  $warning');
    }
    if (result.isEmpty) return true;
    Logger.log('   Symbols for ${result.manifest.release}: '
        '${result.manifest.files.length} file(s) in '
        '${p.relative(result.directory, from: root)}.');
    bool upload = argResults?['upload-symbols'] == true;
    try {
      upload = upload || dvSymbolsProject(root).crashes.uploadSymbolsOnBuild;
    } on ArgumentError {
      // Reported where dartvel.crashes is read.
    }
    if (!upload) return true;
    return dvUploadProjectSymbols(root, release: result.manifest.release);
  }

  /// `dartvel.push`, read strictly; exits the build on a bad declaration.
  DVPushConfig _pushConfig(String root) {
    try {
      return DVPushConfig.parse(_dartvelSection(root)['push']);
    } on ArgumentError catch (error) {
      Logger.log('❌ ${error.name ?? 'dartvel.push'}: ${error.message}');
      exit(1);
    }
  }

  DVWebPushConfig? _webPushConfig(String root) => _pushConfig(root).web;

  DVFcmAppConfig? _androidPushConfig(String root) =>
      _pushConfig(root).androidFcm;

  /// Firebase Cloud Messaging for `PushNotifications` on Android: the bridge
  /// Dart calls, the service Firebase starts, the manifest entry, the Gradle
  /// dependency and the string resources it initialises from, for a project
  /// that declares `dartvel.push.android.fcm`. All of it comes back out when
  /// the declaration does, or when the target is not a Google Play build.
  void _writeAndroidPush(String root, {required bool enabled, String? reason}) {
    final DVFcmAppConfig? declared = _androidPushConfig(root);
    final DVFcmAppConfig? fcm = enabled ? declared : null;
    if (declared != null && !enabled) {
      Logger.log('   Push: dartvel.push.android is not in this build: '
          '${reason ?? 'it is for Google Play builds, and this target has no '
              'Firebase Cloud Messaging.'}');
    }

    final File manifest = File(
        p.join(root, 'android', 'app', 'src', 'main', 'AndroidManifest.xml'));
    if (manifest.existsSync()) {
      final String before = manifest.readAsStringSync();
      final String after = dvAndroidPushManifest(before, include: fcm != null);
      if (after != before) manifest.writeAsStringSync(after);
    }

    final Map<String, String> files = <String, String>{
      dvAndroidPushBridgePath: dvAndroidPushBridgeSource(),
      dvAndroidPushServicePath: dvAndroidPushServiceSource(),
      if (fcm != null) dvAndroidFirebaseResourcesPath: dvAndroidFirebaseResources(fcm),
    };
    for (final String path in <String>[
      dvAndroidPushBridgePath,
      dvAndroidPushServicePath,
      dvAndroidFirebaseResourcesPath,
    ]) {
      final File file = File(p.join(root, path));
      if (fcm != null && files.containsKey(path)) {
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(files[path]!);
      } else if (file.existsSync()) {
        file.deleteSync();
      }
    }

    for (final (String name, bool kotlinScript) in const <(String, bool)>[
      ('android/app/build.gradle.kts', true),
      ('android/app/build.gradle', false),
    ]) {
      final File gradle = File(p.join(root, name));
      if (!gradle.existsSync()) continue;
      final String before = gradle.readAsStringSync();
      final String after = dvAndroidGradleWithPush(before,
          include: fcm != null, kotlinScript: kotlinScript);
      if (after != before) gradle.writeAsStringSync(after);
      if (fcm != null) {
        Logger.log('   Push: Firebase Cloud Messaging linked for project '
            '"${fcm.projectId}". The sending credential is the '
            'FCM_SERVICE_ACCOUNT_JSON secret.');
      }
      return;
    }
    if (fcm != null) {
      Logger.log('⚠️  dartvel.push.android is declared and there is no '
          'android/app/build.gradle to add Firebase to.');
    }
  }

  /// The admin mount the worker leaves alone, when this build serves one.
  String? _serviceWorkerAdminPath(String root) {
    final DVAdminMount admin =
        dvAdminMount(_dartvelSection(root), release: _isReleaseBuild());
    return admin.enabled ? admin.path : null;
  }

  /// The API base path the worker lets GETs through to.
  String _serviceWorkerApiBase(String root) {
    final Object? declared = _dartvelSection(root)['apiBasePath'];
    return declared is String && declared.trim().startsWith('/')
        ? declared.trim()
        : '/api';
  }

  /// Write the SEO head tags into a finished web build.
  ///
  /// Flutter's template leaves the title as the package name and ships no
  /// Open Graph tags, above a body that stays empty until JavaScript runs. A
  /// crawler and a link preview read exactly that, and neither runs the app --
  /// so the page is perfect in a browser and blank everywhere else.
  void _writeSeoHead(String root) {
    final dartvel = _dartvelSection(root);
    final seo = dartvel['seo'];
    final settings = seo is Map ? seo : const <Object?, Object?>{};
    final pwa = dartvel['pwa'];
    final pwaSettings = pwa is Map ? pwa : const <Object?, Object?>{};

    // The title falls back through what is already configured before reaching
    // the package name, which is the value that made this worth fixing.
    final title = dvSeoTitle(
      settings,
      '${pwaSettings['name'] ?? _packageName(root) ?? 'Dartvel'}',
    );
    final description = dvSeoDescription(settings) ??
        (pwaSettings['description'] == null
            ? null
            : '${pwaSettings['description']}');

    final index = File(p.join(root, 'build', 'web', 'index.html'));
    if (!index.existsSync()) return;

    // What the home page says it is called and what it is about. Every other
    // route gets this from dvStaticPage, which is handed the declarations;
    // the loop that does it skips index.html because this function has
    // already written the head, so without this the home page was the one
    // page on the site still carrying dartvel.seo.description.
    final ({String title, String? description}) rootHead = dvRootHead(
      routerSource: _routerSource(root),
      fallbackTitle: title,
      fallbackDescription: description,
    );

    // hreflang, when the site is built for more than one language. A default
    // locale the site does not have is refused rather than written, because
    // it sends x-default to a 404.
    final DVI18nLocales locales = DVI18nLocales.parse(dartvel);
    for (final String problem in locales.problems) {
      Logger.error('   $problem');
    }
    if (locales.problems.isNotEmpty) {
      Logger.log('❌ i18n locales');
      exit(1);
    }
    final (Map<String, String> rootAlternates, String? rootDefault) =
        _alternatesFor(root, '/');
    final head = dvSeoHead(
      title: rootHead.title,
      description: rootHead.description,
      siteUrl: settings['siteUrl'] as String?,
      image: settings['image'] as String?,
      // The site's name stays the site's name. Only the page's own title and
      // description come from the page.
      siteName: settings['siteName'] as String? ?? title,
      alternates: rootAlternates,
      defaultAlternate: rootDefault,
    );
    // The site's own WebSite block, which belongs on the root and nowhere
    // else -- repeating it per page tells a crawler the site begins again at
    // each URL. The root is written here rather than by dvStaticPage, which
    // is why it had none while every inner page did.
    final rootJsonLd = dvStructuredData(
      route: '/',
      title: title,
      siteName: settings['siteName'] as String? ?? title,
      description: description,
      siteUrl: settings['siteUrl'] as String?,
      image: dvAbsoluteAsset(
          settings['image'] as String?, settings['siteUrl'] as String?),
    );

    final before = index.readAsStringSync();
    var after = dvSeoApply(
        before, rootJsonLd.isEmpty ? head : '$head\n$rootJsonLd');
    // The application favicon, if the project configured one. Applied here as
    // well as to the inner pages, because a root wearing a different icon
    // from every other page on the site is the kind of inconsistency nobody
    // reports and everybody notices.
    after = dvApplyFavicon(
      after,
      dvBuildFavicon(
        root: root,
        webRoot: Directory(p.join(root, 'build', 'web')),
        declared: settings['favicon'] as String?,
      ),
    );
    // The body is empty until JavaScript runs, so a crawler, a link preview
    // and a reader with scripting off all see nothing.
    //
    // From the semantics tree where there is one, which is the structure the
    // application declares. The root took the source-literal path while every
    // other route took the tree, so the home page alone shipped its eyebrow
    // as an <h1>, its sentences split across three paragraphs, and the string
    // 'RobotoMono' as a paragraph of its own.
    final String? semantics = _semanticHtmlFor(root, '/');
    after = semantics != null
        ? dvApplyPageHtml(after, semantics, path: '/')
        : dvApplyPageText(after, _routeText(root)['/'] ?? const <String>[],
            path: '/');
    if (after == before) return;
    index.writeAsStringSync(after);
    Logger.log('   SEO head written for "$title".');
  }

  /// Write per-route HTML, a sitemap and robots.txt into a finished web build.
  ///
  /// Without this a static host serves one index.html for every route, which
  /// is `flutter build web` with extra steps: four URLs, one title, one
  /// description, one body. Prerendered text is used where `dartvel prerender`
  /// captured it, and a page still gets its own head tags where it did not.
  /// Every page this build should produce.
  ///
  /// The router's own routes, minus the templates -- `/posts/:slug` is a shape
  /// that matches at run time and is not a page, and writing it out makes a
  /// directory with a colon in its name that nothing requests -- plus the
  /// concrete paths those templates stand for, which only the application can
  /// enumerate because they come from its database.
  Future<List<String>> _pagesToGenerate(String root) =>
      _pages.resolve(root);

  /// Asked by the service worker, the route pages and the semantics capture
  /// alike. Each used to run the application's resolver again -- a flutter
  /// test compile apiece -- and print every provider error once per step.
  late final DVStaticPathsCache _pages = DVStaticPathsCache(_resolvePages);

  Future<List<String>> _resolvePages(String root) async {
    final List<String> declared = _generatedRoutes(root);
    final List<String> concrete = dvConcreteRoutes(declared);
    final int templates = declared.length - concrete.length;

    if (templates == 0) return concrete;
    if (!_profile.resolvesStaticPaths) {
      Logger.log('   Development build: $templates parameterised route(s) not resolved to pages '
          '(the server renders them on request).');
      return concrete;
    }

    final List<String> resolved = await dvResolveStaticPaths(root);
    if (resolved.isEmpty) {
      Logger.log('   $templates parameterised route(s) resolved to no pages. '
          'A model page needs generatePages or a publicPathsResolver.');
      return concrete;
    }

    // Only pages a declared route can serve. The manifest derives its route
    // from the model's name and nothing checked the router had one, so this
    // was generating /products/pro-kit for an application whose router has no
    // /products at all: a crawler follows the link, gets HTML, and the app
    // boots and renders its own not-found page.
    final List<String> served =
        dvServedStaticPaths(resolved, declared: declared);
    final int stranded = resolved.length - served.length;
    if (stranded > 0) {
      // generatePages generates its own route, so what lands here is
      // a publicPathsResolver naming paths for a page the application has
      // not written. Saying which is the difference between a warning
      // someone can act on and one they cannot.
      Logger.log('   $stranded page(s) were not written: no route serves '
          'them. A publicPathsResolver names the paths for a page you write; '
          'if you meant Dartvel to write it, use generatePages: true.');
    }
    if (served.isEmpty) return concrete;

    Logger.log('   $templates parameterised route(s) expanded to '
        '${served.length} page(s).');
    return <String>{...concrete, ...served}.toList()..sort();
  }

  /// Take the whitespace and the comments out of what the build wrote.
  ///
  /// Every reader downloads this, and none of them reads it. The pass leaves
  /// dart2js's own output and the application's bundled assets alone.
  void _minifyWebOutput(String root) {
    final DVMinifyReport report =
        dvMinifyBuildOutput(root, enabled: argResults?['minify'] != false);
    if (report.files == 0) return;
    Logger.log('   ${dvMinifySummary(report)}');
  }

  /// Capture each route's semantics tree from the finished build.
  ///
  /// The crawler-visible HTML is built from these. Without the capture the
  /// pages fall back to reading string literals out of the page source, which
  /// cannot tell a heading from a sentence and produces no links at all.
  DVBuildCache get _buildCache => DVBuildCache(
    _projectRoot,
    // Shared by every checkout of the app (dvSharedBuildCacheRoot).
    root: dvSharedBuildCacheRoot(_projectRoot),
    enabled: argResults?['cache'] as bool? ?? true,
  );

  String? _cachedFlutterVersion;

  /// Flutter's framework and engine revisions: a different Flutter is a
  /// different build of the same sources.
  Future<String> _flutterVersion() async {
    if (_cachedFlutterVersion != null) return _cachedFlutterVersion!;
    try {
      final ProcessResult result = await Process.run('flutter', <String>[
        '--version',
        '--machine',
      ], runInShell: true);
      final Object? decoded = jsonDecode('${result.stdout}');
      _cachedFlutterVersion = decoded is Map
          ? '${decoded['frameworkRevision']}/${decoded['engineRevision']}/${decoded['dartSdkVersion']}'
          : '${result.stdout}';
    } on Object {
      // Unknown is its own key: never reused across a Flutter we cannot name.
      _cachedFlutterVersion =
          'unknown-${DateTime.now().microsecondsSinceEpoch}';
    }
    return _cachedFlutterVersion!;
  }

  /// What every route's capture reads: every file of the web output except
  /// the app's code files (tracked per route) and the prefetch manifest,
  /// which the capture itself refuses to serve.
  String _captureStaticHash(Directory web) =>
      dvCaptureStaticHash(web, skip: const <String>{dvPrefetchManifestFile});

  /// The browser the read draws in, by path and version: another Chrome may
  /// lay a page out otherwise. Never downloads one to find out.
  Future<String> _browserIdentity() async {
    final String? path = dvSystemChrome();
    if (path == null) {
      return 'cached ${dvNewestCachedChrome(puppeteer.puppeteer.userCachePath) ?? 'none'}';
    }
    try {
      final ProcessResult version = await Process.run(path, <String>['--version']);
      return '$path ${version.stdout}'.trim();
    } on Object {
      return path;
    }
  }

  /// [route]'s capture outputs (its tree and its images), copied into a
  /// directory of their own for the cache.
  Directory _collectCaptureOutputs(String root, String route) {
    final Directory outputs = Directory(
      p.join(root, '.dart_tool', 'dartvel_capture_store', '${route.hashCode}'),
    );
    if (outputs.existsSync()) outputs.deleteSync(recursive: true);
    outputs.createSync(recursive: true);
    final File tree = File(dvSemanticsPathFor(root, route));
    final File images = File(dvCapturedImagesPathFor(root, route));
    if (tree.existsSync()) tree.copySync(p.join(outputs.path, 'tree.json'));
    if (images.existsSync())
      images.copySync(p.join(outputs.path, 'images.json'));
    final File layout = File(dvLayoutCapturePathFor(root, route));
    if (layout.existsSync()) layout.copySync(p.join(outputs.path, 'layout.json'));
    final File context = File(dvCaptureContextPathFor(root, route));
    if (context.existsSync()) context.copySync(p.join(outputs.path, 'context.json'));
    final File cardPlan = File(dvSeoCardPlanPathFor(root, route));
    if (cardPlan.existsSync()) cardPlan.copySync(p.join(outputs.path, 'card.json'));
    final File card = File(dvSeoCardPathFor(root, route));
    if (card.existsSync()) card.copySync(p.join(outputs.path, 'card.jpg'));
    return outputs;
  }

  /// Puts a cached capture of [route] back where the capture writes it.
  void _placeCaptureOutputs(String root, String route, Directory outputs) {
    final File tree = File(p.join(outputs.path, 'tree.json'));
    final File images = File(p.join(outputs.path, 'images.json'));
    final File treeTarget = File(dvSemanticsPathFor(root, route));
    treeTarget.parent.createSync(recursive: true);
    if (tree.existsSync()) tree.copySync(treeTarget.path);
    if (images.existsSync())
      images.copySync(dvCapturedImagesPathFor(root, route));
    final File layout = File(p.join(outputs.path, 'layout.json'));
    final File layoutTarget = File(dvLayoutCapturePathFor(root, route));
    if (layout.existsSync()) {
      layout.copySync(layoutTarget.path);
    } else if (layoutTarget.existsSync()) {
      layoutTarget.deleteSync();
    }
    final File context = File(p.join(outputs.path, 'context.json'));
    final File contextTarget = File(dvCaptureContextPathFor(root, route));
    if (context.existsSync()) {
      contextTarget.parent.createSync(recursive: true);
      context.copySync(contextTarget.path);
    } else if (contextTarget.existsSync()) {
      contextTarget.deleteSync();
    }
    // The route's link-preview card: an unchanged page keeps the card drawn
    // for it, and is not drawn again.
    for (final (String name, String target) in <(String, String)>[
      ('card.json', dvSeoCardPlanPathFor(root, route)),
      ('card.jpg', dvSeoCardPathFor(root, route)),
    ]) {
      final File cached = File(p.join(outputs.path, name));
      final File placed = File(target);
      if (cached.existsSync()) {
        cached.copySync(placed.path);
      } else if (placed.existsSync()) {
        placed.deleteSync();
      }
    }
  }

  /// [route]'s link-preview picture for its head: the page's own image or the
  /// card the capture drew, copied into [web] (`og/<route>.<hash>.jpg`). Null
  /// when it has neither, and `dartvel.seo.image` applies.
  ({String image, int? width, int? height})? _seoCardImage(
          String root, Directory web, String route) =>
      dvPlaceSeoCard(root, web.path, route);

  /// What the capture hands the app for each route's card: the title and
  /// description its head carries, the site name and the app icon.
  DVSeoCardInputs _seoCardInputs(String root, List<String> routes, String webRoot) {
    final Map<Object?, Object?> dartvel = _dartvelSection(root);
    final Object? seo = dartvel['seo'];
    final Map<Object?, Object?> settings = seo is Map ? seo : const <Object?, Object?>{};
    final Object? pwa = dartvel['pwa'];
    final Map<Object?, Object?> pwaSettings = pwa is Map ? pwa : const <Object?, Object?>{};
    final String baseTitle = dvSeoTitle(settings, _packageName(root) ?? 'Dartvel');
    final String siteName = settings['siteName'] as String? ?? baseTitle;
    final String routerSource = _routerSource(root);
    final Map<String, String> declared = dvRouteTitles(routerSource);
    final Map<String, String> declaredDescriptions = dvRouteDescriptions(routerSource);
    final ({String title, String? description}) rootHead = dvRootHead(
      routerSource: routerSource,
      fallbackTitle: dvSeoTitle(settings, '${pwaSettings['name'] ?? _packageName(root) ?? 'Dartvel'}'),
      fallbackDescription: dvSeoDescription(settings) ??
          (pwaSettings['description'] == null ? null : '${pwaSettings['description']}'),
    );
    final String webDir = p.join(root, 'build', 'web');
    return DVSeoCardInputs(
      siteName: siteName,
      logo: dvSeoCardLogo(webRoot),
      appCode: dvSeoCardAppCode(webRoot),
      cacheDir: p.join(root, '.dart_tool', 'dartvel_seo_cards'),
      heads: <String, ({String title, String? description})>{
        for (final String route in routes)
          route: route == '/'
              ? rootHead
              : (
                  title: _prerendered(webDir, route)?.title ??
                      declared[route] ??
                      dvRouteFallbackTitle(route, baseTitle),
                  description: declaredDescriptions[route] ?? dvSeoDescription(settings),
                ),
      },
    );
  }

  Future<void> _captureSemantics(String root, {bool server = false}) async {
    final Stopwatch clock = Stopwatch()..start();
    String? detail;
    try {
      detail = await _captureSemanticsTimed(root, server: server);
    } finally {
      _timings.add('semantics + SSR-first layout read', clock.elapsed, detail: detail);
    }
  }

  /// [_captureSemantics], saying what it read for the timings table.
  Future<String?> _captureSemanticsTimed(String root, {bool server = false}) async {
    // First, whatever else this build does: a guarded route is never
    // captured, so an old capture of it would be served as its page.
    final Set<String> guarded = dvGuardedRoutes(_routerSource(root));
    dvForgetGuardedCaptures(root, guarded);
    // And what an earlier build saw a guard do: the guard may have changed.
    final File signedOutFile = File(dvSignedOutPathFor(root));
    if (signedOutFile.existsSync()) signedOutFile.deleteSync();
    // Asked for explicitly. The build is otherwise right to refuse to ship
    // pages with no crawler-visible content, and this is the one way to say
    // the pages are not going to be served to anybody.
    if (argResults?['prerender'] == false) {
      Logger.log(
        '   Skipping the semantics capture: --no-prerender. Every '
        'page in this build has an empty body to a crawler.',
      );
      return null;
    }
    // A development build is for the person editing it, not for crawlers:
    // no capture unless --prerender asks (dartvel deploy --dev).
    if (_profile.isDevelopment && !(argResults?.wasParsed('prerender') ?? false)) {
      Logger.log('   Development build: no semantics capture (pages are drawn by the app; '
          '--prerender to read them as a release build does).');
      return null;
    }
    final web = Directory(p.join(root, 'build', 'web'));
    if (!web.existsSync()) return null;
    // Where each guarded route's own guard sends somebody signed out, for the
    // server to send a signed-out request to the same place (guard_probe.dart).
    // A guard that keeps a signed-out visitor in place shows them the page
    // itself, a sign-in form, and that is read below like any public page.
    Set<String> keptInPlace = const <String>{};
    if (server && guarded.isNotEmpty) {
      final Stopwatch probeClock = Stopwatch()..start();
      Logger.log('   Asking ${guarded.length} guarded route(s) where a signed-out visitor goes...');
      final Map<String, String>? landed = await dvProbeSignedOut(
        projectRoot: root,
        webRoot: web.path,
        guarded: guarded,
        concurrency: dvCaptureConcurrency(
          processors: Platform.numberOfProcessors,
          requested: argResults?['capture-jobs'] as String?,
          availableMemoryMb: dvAvailableMemoryMb(),
        ),
      );
      keptInPlace = dvKeptInPlace(landed ?? const <String, String>{});
      _timings.add('guards, signed out', probeClock.elapsed,
          depth: 1,
          detail: landed == null ? 'no browser' : '${landed.length} of ${guarded.length} settled');
    }
    final List<String> pages = await _pagesToGenerate(root);
    final routes = dvRoutesToCapture(
      routes: pages,
      guarded: guarded.difference(keptInPlace),
    );
    // And each guarded route again, signed in as the stand-in session, for
    // the server to send a signed-in reader the real page (guarded_capture
    // .dart). Only where a request can be told signed in from signed out:
    // a static build serves one file to everybody. A guard that keeps
    // signed-out visitors in place has its signed-out screen in that slot.
    final List<String> signedInRoutes = <String>[
      if (server)
        for (final String route in pages)
          if (guarded.contains(route) && !keptInPlace.contains(route)) route,
    ];
    if (routes.isEmpty && signedInRoutes.isEmpty) return null;

    // Each route's capture is cached under (every file of the web output but
    // the app's code, the route, the capture's version, the browser), with
    // the code files the route's tab fetched beside it (capture_deps.dart):
    // it is reused while those are byte-identical too. An edit to one page
    // re-reads the routes that ran its code, not every route.
    final DVBuildCache cache = _buildCache;
    final String webHash = cache.enabled ? _captureStaticHash(web) : '';
    final String browser = cache.enabled ? await _browserIdentity() : '';
    // What each route's link-preview card is drawn from besides the page:
    // its head, the site name and the app icon.
    final DVSeoCardInputs cards = _seoCardInputs(root, routes, web.path);
    DVContentHash captureKey(String route) => DVContentHash()
      ..addText('stage', 'semantics')
      ..addText('web', webHash)
      ..addText('route', route)
      ..addText('capture', '$dvSemanticsCaptureVersion')
      ..addText('layout', DVSplash.of(root).ssrFirstWidths.join(','))
      ..addText('dartvel', dartvelCliVersion)
      ..addText('browser', browser)
      ..addText('cards', cards.captureIdentity)
      ..addText('head', '${cards.heads[route]?.title}|${cards.heads[route]?.description}');
    // One stage per web output: every route's capture of one build is a
    // group, and the newest three groups are kept.
    final String captureStage =
        'semantics-${webHash.isEmpty ? 'off' : webHash.substring(0, 16)}';
    final List<String> toCapture = <String>[];
    // The routes share their code: each file is hashed once, not per route.
    final DVAppCodeHashes codeHashes = DVAppCodeHashes(web);
    int reused = 0;
    for (final String route in routes) {
      final Directory outputs = Directory(
        p.join(
          root,
          '.dart_tool',
          'dartvel_capture_restore',
          '${route.hashCode}',
        ),
      );
      final File deps = File(p.join(outputs.path, 'deps.json'));
      final Map<String, String>? recorded = cache.enabled &&
              cache.restore(captureStage, captureKey(route).digest, outputs) &&
              deps.existsSync()
          ? dvDecodeCaptureDeps(deps.readAsStringSync())
          : null;
      if (recorded != null && dvCaptureDepsHold(recorded, web, hashes: codeHashes)) {
        _placeCaptureOutputs(root, route, outputs);
        reused++;
      } else {
        toCapture.add(route);
      }
    }
    int captured = 0;
    bool browserAvailable = true;
    String? readDetail = reused == 0 ? null : 'all $reused routes reused';
    if (toCapture.isNotEmpty) {
      Logger.log(
        '   Reading the semantics tree for ${toCapture.length} routes'
        '${reused == 0 ? '' : ' ($reused unchanged, reused)'}...',
      );
      final DVCaptureRun fresh = await dvCaptureSemantics(
        projectRoot: root,
        webRoot: web.path,
        routes: toCapture,
        concurrency: dvCaptureConcurrency(
          processors: Platform.numberOfProcessors,
          requested: argResults?['capture-jobs'] as String?,
          availableMemoryMb: dvAvailableMemoryMb(),
        ),
        inApp: argResults?['capture-in-app'] as bool? ?? true,
        layoutWidths: DVSplash.of(root).ssrFirstWidths,
        cards: cards,
      );
      captured = fresh.captured;
      browserAvailable = fresh.browserAvailable;
      readDetail = dvCaptureTimesSummary(fresh, reused: reused);
      if (cache.enabled && fresh.browserAvailable) {
        for (final String route in toCapture) {
          final Directory outputs = _collectCaptureOutputs(root, route);
          if (outputs.listSync().isNotEmpty) {
            File(p.join(outputs.path, 'deps.json')).writeAsStringSync(
                dvEncodeCaptureDeps(dvAppCodeHashes(
                    web, fresh.appCode[route] ?? const <String>{})));
            cache.store(
              captureStage,
              captureKey(route).digest,
              outputs,
              prune: false,
            );
          }
          outputs.deleteSync(recursive: true);
        }
      }
      if (cache.enabled) cache.pruneGroups('semantics-');
    } else {
      Logger.log(
        '   Semantics trees: all ${routes.length} routes unchanged, reused.',
      );
    }
    final Directory restoreArea = Directory(
      p.join(root, '.dart_tool', 'dartvel_capture_restore'),
    );
    if (restoreArea.existsSync()) restoreArea.deleteSync(recursive: true);
    // The guarded routes, signed in. Not counted against the public capture:
    // a route the stand-in cannot open is served as the app shell, which is
    // a page, not a gap (guarded_capture.dart).
    if (signedInRoutes.isNotEmpty && browserAvailable) {
      final Stopwatch signedInClock = Stopwatch()..start();
      Logger.log('   Reading ${signedInRoutes.length} guarded route(s) signed in as the stand-in session...');
      final DVCaptureRun signedInRun = await dvCaptureSemantics(
        projectRoot: root,
        webRoot: web.path,
        routes: signedInRoutes,
        concurrency: dvCaptureConcurrency(
          processors: Platform.numberOfProcessors,
          requested: argResults?['capture-jobs'] as String?,
          availableMemoryMb: dvAvailableMemoryMb(),
        ),
        inApp: argResults?['capture-in-app'] as bool? ?? true,
        layoutWidths: DVSplash.of(root).ssrFirstWidths,
        answers: dvSignedInCaptureAnswers(root),
        signedIn: true,
      );
      Logger.log('   Signed in: ${signedInRun.captured} of ${signedInRoutes.length} guarded route(s) captured; '
          'the rest are the app shell for a signed-in reader.');
      _timings.add('guarded routes, signed in', signedInClock.elapsed,
          depth: 1, detail: '${signedInRun.captured} of ${signedInRoutes.length}');
    }
    final DVCaptureRun run = DVCaptureRun(
      captured: captured + reused,
      browserAvailable: browserAvailable,
    );
    final verdict = dvVerifyCapture(
      captured: run.captured,
      expected: routes.length,
      browserAvailable: run.browserAvailable,
    );
    if (verdict.ok) {
      if (verdict.message != null) {
        // Built, and worse for it. Loud enough to notice, not fatal: there is
        // nothing on this machine to fix.
        Logger.log('   ⚠ ${verdict.message}');
      } else {
        Logger.log('   Captured ${run.captured} of ${routes.length}.');
      }
      // Only when there is a tree to judge. An accessibility audit of the
      // page-text fallback would report the fallback, not the application.
      if (run.browserAvailable) _auditAccessibility(root, routes);
      return readDetail;
    }

    // Fatal rather than a warning. A build that ships most of its SEO and
    // reports success hides the failure until someone checks a search result
    // weeks later, and the fix -- rerun it -- costs a minute.
    Logger.error('   ${verdict.message}');
    Logger.log('❌ semantics capture incomplete');
    exit(1);
  }

  /// Fails the build on an accessibility regression.
  ///
  /// The captured semantics tree is what a screen reader will actually be
  /// handed, so it is the right thing to judge -- better than the source, which
  /// only suggests what the tree might become.
  ///
  /// Fatal, for the same reason the capture itself is: an accessibility check
  /// that warns is a check that gets scrolled past, and nothing else in the
  /// pipeline fails a release on this.
  void _auditAccessibility(String root, List<String> routes) {
    final List<DVA11yFinding> findings = <DVA11yFinding>[];
    for (final String route in routes) {
      final File file = File(dvSemanticsPathFor(root, route));
      if (!file.existsSync()) continue;
      final File drawn = File(dvCaptureContextPathFor(root, route));
      DVCaptureContext capture = DVCaptureContext(
        treePath: p.relative(file.path, from: root),
      );
      if (drawn.existsSync()) {
        try {
          capture = DVCaptureContext.fromJson(
            jsonDecode(drawn.readAsStringSync()) as Map<String, Object?>,
            treePath: capture.treePath,
          );
        } on FormatException {
          // Unreadable: judged as a page drawn with everything it asked for,
          // which is the stricter reading.
        }
      }
      findings.addAll(dvAuditSemantics(
        route: route,
        nodes: DVSemanticNode.listFromJson(file.readAsStringSync()),
        capture: capture,
      ));
    }

    // A documented waiver sets a finding aside; a waiver with no reason, or
    // one naming a rule the audit does not have, is refused as configuration.
    final DVA11yWaivers waivers = DVA11yWaivers.parse(_dartvelSection(root));
    for (final String problem in waivers.problems) {
      Logger.error('   $problem');
    }
    if (waivers.problems.isNotEmpty) {
      Logger.log('❌ accessibility waivers');
      exit(1);
    }
    final DVA11yVerdict verdict = waivers.apply(findings);

    for (final DVA11yFinding finding in verdict.waived) {
      Logger.log('   waived: $finding');
    }
    // Not failed: what the capture could not judge without the page's data.
    for (final DVA11yFinding finding in verdict.advisories) {
      Logger.log('   ⚠ $finding');
    }
    for (final DVA11yWaiver waiver in verdict.unused) {
      // Either a typo or a finding since fixed; either way not for ever.
      Logger.log('   ⚠ waiver matched nothing: ${waiver.route} ${waiver.rule} '
          '(${waiver.reason})');
    }
    if (verdict.ok) {
      Logger.log('   Accessibility: ${routes.length} route(s), '
          '${verdict.waived.isEmpty ? 'nothing to fix' : '${verdict.waived.length} waived'}'
          '${verdict.advisories.isEmpty ? '' : ', ${verdict.advisories.length} to check with real data'}.');
      return;
    }

    for (final DVA11yFinding finding in verdict.failing) {
      Logger.error('   $finding');
    }
    Logger.log('❌ ${verdict.failing.length} accessibility finding(s)');
    exit(1);
  }

  /// The crawler-visible HTML for [route], from a semantics dump if the
  /// prerender step wrote one.
  ///
  /// `dartvel build web --prerender` drives a browser over each route and
  /// writes `.dart_tool/dartvel_semantics/<route>.json`. Absent that, this
  /// returns null and the caller falls back to the source-literal extractor,
  /// so a build with no browser still produces something rather than failing.
  String? _semanticHtmlFor(String root, String route) {
    // Worked out for every route at once, on several cores, by
    // [_primeSemanticHtml] once the capture is done.
    if (_semanticHtml.containsKey(route)) return _semanticHtml[route];
    // SSR-first: laid out as the app's first frame draws the page, from what
    // the capture recorded at each width, in the app's own fonts.
    return dvRouteSemanticHtml(root, route,
        ssrFirst: DVSplash.of(root).ssrFirst,
        fonts: dvLayoutFonts(p.join(root, 'build', 'web')));
  }

  /// Each route's document, once [_primeSemanticHtml] has worked them out.
  final Map<String, String?> _semanticHtml = <String, String?>{};

  /// [_semanticHtmlFor] for every one of [routes], in isolates: the same
  /// documents, laid out on every core instead of one after another.
  ///
  /// A route whose capture files, fonts, pubspec and Dartvel code are what
  /// an earlier build laid out gets the document that build kept
  /// ([DVDocumentCache]).
  Future<void> _primeSemanticHtml(String root, List<String> routes) async {
    _semanticHtml.addAll(await dvRouteSemanticHtmlInParallel(root, routes,
        ssrFirst: DVSplash.of(root).ssrFirst,
        fonts: dvLayoutFonts(p.join(root, 'build', 'web')),
        cache: _documentCache(root)));
  }

  /// Each route's document and the data-page theme, kept between builds of
  /// the app in its shared build cache; null with --no-cache or when this
  /// Dartvel runs from its sources (dvToolIdentity).
  DVDocumentCache? _documentCache(String root) => _documentCaches.putIfAbsent(
      root,
      () => DVDocumentCache.open(dvSharedBuildCacheRoot(root),
          toolIdentity: dvToolIdentity(), enabled: argResults?['cache'] as bool? ?? true)
        ?..prune());

  final Map<String, DVDocumentCache?> _documentCaches = <String, DVDocumentCache?>{};

  /// Each route's page, as both targets render it: `dartvel build web` at
  /// build time and the web-server binary on request, from its manifest.
  Map<String, DVRoutePage> _routePages(String root, List<String> routes,
      {DVHosts hosts = DVHosts.none}) {
    final web = Directory(p.join(root, 'build', 'web'));
    final dartvel = _dartvelSection(root);
    final seo = dartvel['seo'];
    final settings = seo is Map ? seo : const <Object?, Object?>{};
    final pwa = dartvel['pwa'];
    final pwaSettings = pwa is Map ? pwa : const <Object?, Object?>{};
    final String? siteUrl = settings['siteUrl'] as String?;
    final Map<String, List<String>> routeText = _routeText(root);
    final String baseTitle = dvSeoTitle(settings, _packageName(root) ?? 'Dartvel');
    final String siteName = settings['siteName'] as String? ?? baseTitle;
    // What each page calls itself, which is better than anything derivable
    // from the path, and what each says it is *about*: without that every
    // page shipped dartvel.seo.description and competed for one snippet.
    final Map<String, String> declared = dvRouteTitles(_routerSource(root));
    final Map<String, String> declaredDescriptions =
        dvRouteDescriptions(_routerSource(root));
    // The home page's head is its declared title and description, falling
    // back through what dartvel.seo and dartvel.pwa configure.
    final ({String title, String? description}) rootHead = dvRootHead(
      routerSource: _routerSource(root),
      fallbackTitle: dvSeoTitle(settings,
          '${pwaSettings['name'] ?? _packageName(root) ?? 'Dartvel'}'),
      fallbackDescription: dvSeoDescription(settings) ??
          (pwaSettings['description'] == null
              ? null
              : '${pwaSettings['description']}'),
    );
    // Which icon each generated model page wears, and what each says it is:
    // `@DVModel(favicon:)` and `@DVModel(schemaType:)`, with dartvel.seo's
    // favicon as the application-wide fallback.
    final String modelPages = _modelPagesSource(root);
    final Map<String, String> modelFavicons = dvModelPageFavicons(modelPages);
    final String? seoFavicon = settings['favicon'] as String?;
    final Map<String, String> modelSchemaTypes =
        dvModelPageSchemaTypes(modelPages);

    // [hosts] (dartvel.hosts, web-server builds only): a page owned by another
    // host takes that host's name, and its description where it declared
    // none of its own.
    // A guarded route the build did not capture signed in is the app shell for
    // a signed-in reader: these pages as links, its declared title and
    // description, never its source literals (guarded_capture.dart).
    final Set<String> guarded = dvGuardedRoutes(_routerSource(root));
    final Map<String, String> signedInNavigation = dvSignedInNavigation(
      guarded: <String>[for (final String route in routes) if (guarded.contains(route)) route],
      titles: declared,
    );
    final Map<String, DVRoutePage> pages = <String, DVRoutePage>{};
    for (final String route in routes) {
      final bool home = route == '/';
      final meta = home ? null : _prerendered(web.path, route);
      final String? modelTemplate =
          dvTemplateFor(route, modelSchemaTypes.keys);
      final (Map<String, String> alternates, String? defaultAlternate) =
          _alternatesFor(root, route);
      final ({String image, int? width, int? height})? card =
          _seoCardImage(root, web, route);
      pages[route] = DVRoutePage(
        route: route,
        title: home
            ? rootHead.title
            : meta?.title ??
                declared[route] ??
                dvRouteFallbackTitle(route, baseTitle),
        description: home
            ? rootHead.description
            : dvHostPageDescription(hosts, route,
                declared: declaredDescriptions[route],
                site: dvSeoDescription(settings)),
        content: meta?.content,
        siteUrl: siteUrl,
        // The page's own picture, else the card the capture drew for it, else
        // the app's seo.image: per page before global, as every SEO field.
        image: card?.image ?? settings['image'] as String?,
        imageWidth: card?.width,
        imageHeight: card?.height,
        siteName: dvHostPageSiteName(hosts, route, siteName),
        alternates: alternates,
        defaultAlternate: defaultAlternate,
        favicon: dvBuildFavicon(
          root: root,
          webRoot: web,
          declared: dvPageFavicon(route, modelFavicons, application: seoFavicon),
        ),
        schemaType:
            modelTemplate == null ? null : modelSchemaTypes[modelTemplate],
        // The semantics tree when there is one: the structure the application
        // declares -- headings, links, landmarks, code -- and the same one a
        // screen reader is given. The source-literal lines only when nothing
        // was captured; they cannot tell a heading from a sentence and carry
        // no links at all.
        html: _semanticHtmlFor(root, route),
        text: routeText[route] ?? const <String>[],
      );
      if (guarded.contains(route)) {
        pages[route] = dvGuardedRoutePage(pages[route]!, navigation: signedInNavigation);
      }
    }
    return pages;
  }

  void _logUncaptured(String route) {
    Logger.log('   ⚠ $route has no captured page; its crawler text is the '
        'plain lines from its source.');
  }

  /// sitemap.xml for [routes]. Written before the capture as well as after it:
  /// the readable /sitemap page reads this file, and a capture that ran before
  /// it existed recorded that page still loading.
  void _writeSitemapXml(String root, Directory web, List<String> routes, String siteUrl, DVSitemapConfig sitemapConfig) {
    File(p.join(web.path, 'sitemap.xml')).writeAsStringSync(dvSitemap(
      routes: routes,
      siteUrl: siteUrl,
      // Sitemap-only: a mount with sitemap: exclude is still answered by
      // the server and still redirected to, and is not advertised here.
      federated: dvFederatedSitemapRoutes(root).keys.toList(),
      guarded: dvGuardedRoutes(_routerSource(root)),
      entries: dvSitemapEntries(_routerSource(root)),
      defaults: sitemapConfig.defaults,
      exclude: sitemapConfig.exclude,
    ));
  }

  /// The same sitemap.xml, before the capture loads any page.
  Future<void> _writeSitemapBeforeCapture(String root) async {
    final web = Directory(p.join(root, 'build', 'web'));
    if (!web.existsSync()) return;
    final seo = _dartvelSection(root)['seo'];
    final String? siteUrl = seo is Map ? seo['siteUrl'] as String? : null;
    if (siteUrl == null || siteUrl.isEmpty) return;
    final DVSitemapConfig sitemapConfig = dvSitemapConfig(_dartvelSection(root));
    if (!sitemapConfig.enabled) return;
    final List<String> routes = await _pagesToGenerate(root);
    final DVHosts hosts = dvHostsConfig(_dartvelSection(root)).hosts;
    if (hosts.isEmpty) {
      _writeSitemapXml(root, web, routes, siteUrl, sitemapConfig);
      return;
    }
    // With dartvel.hosts the server answers each host with only its own
    // entries. The capture reads the page as the primary host is served it,
    // so it gets the primary host's file; the manifest step writes the full
    // host-aware one afterwards.
    final String full = dvSitemap(
      routes: routes,
      siteUrl: siteUrl,
      federated: dvFederatedSitemapRoutes(root).keys.toList(),
      guarded: dvGuardedRoutes(_routerSource(root)),
      entries: dvSitemapEntries(_routerSource(root)),
      defaults: sitemapConfig.defaults,
      exclude: sitemapConfig.exclude,
      publicUrl: hosts.publicUrl,
    );
    File(p.join(web.path, 'sitemap.xml')).writeAsStringSync(dvSitemapForOrigin(full, hosts.primaryMatch.origin));
  }

  Future<void> _writeStaticPages(String root) async {
    final web = Directory(p.join(root, 'build', 'web'));
    final index = File(p.join(web.path, 'index.html'));
    if (!index.existsSync()) return;

    final dartvel = _dartvelSection(root);
    final seo = dartvel['seo'];
    final settings = seo is Map ? seo : const <Object?, Object?>{};
    final siteUrl = settings['siteUrl'] as String?;

    final routes = await _pagesToGenerate(root);
    // Before the early return, so an application with no pages left also
    // loses the ones it used to have.
    final List<String> stale = dvRemoveStaleRoutePages(
      webRoot: web,
      sourceWeb: Directory(p.join(root, 'web')),
      routes: routes,
    );
    if (stale.isNotEmpty) {
      Logger.log('   Removed ${stale.length} page(s) for routes that no '
          'longer exist: ${stale.join(', ')}');
    }
    if (routes.isEmpty) return;
    final baseTitle = dvSeoTitle(settings, _packageName(root) ?? 'Dartvel');
    // The template Flutter wrote, cleaned before anything is built from it:
    // its two developer-facing comments and its package-name iOS title
    // otherwise reach production on every page.
    final shell = dvCleanShell(
      index.readAsStringSync(),
      siteName: settings['siteName'] as String? ?? baseTitle,
    );
    // The same pages the web server renders on request, rendered by the same
    // function: the only difference between the two targets is when.
    await _primeSemanticHtml(root, routes);
    final Map<String, DVRoutePage> pages = _routePages(root, routes);
    var written = 0;

    for (final String route in routes) {
      final target = dvStaticRoutePath(route);
      // The root is written last, below: it is the shell every other page is
      // made from until then.
      if (target == null || target == 'index.html') continue;
      File(p.join(web.path, target))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(dvRenderRoutePage(shell, pages[route]!,
            onUncaptured: _logUncaptured));
      written++;
    }
    final DVRoutePage? home = pages['/'];
    if (home != null) {
      index.writeAsStringSync(
          dvRenderRoutePage(shell, home, onUncaptured: _logUncaptured));
    }

    // Once the not-found route is on disk, under the name the hosts that
    // cannot be told otherwise look for. GitHub Pages, Netlify and S3
    // website hosting each hard-code 404.html; a site carrying only
    // /404/index.html falls back to their branding on the one page where
    // branding is the least useful thing it could show.
    //
    // Here rather than with the worker, because it is not the worker's: it is
    // what a host serves for a request that never reached a browser at all,
    // and it was written inside the PWA block until now, so a project with
    // `dartvel.pwa.enabled: false` shipped none.
    final File? hostNotFound = dvHostNotFoundDocument(web);
    if (hostNotFound != null) {
      Logger.log('   ${p.relative(hostNotFound.path, from: web.path)} is a '
          'copy of the not-found page, for the hosts that look for that name.');
    }

    // After every page is on disk, root included: each names its own
    // deferred parts and first-frame images in its head, and the manifest
    // tells a link to it what to fetch early.
    final DVPrefetchSummary prefetch = dvWriteRoutePrefetch(
      projectRoot: root,
      webRoot: web.path,
      routerSource: _routerSource(root),
      routes: routes,
      wasmModules: _wasmModules,
    );
    Logger.log('   Preloads: ${prefetch.pages} page(s) name their own code '
        'and ${prefetch.images} image(s).');

    if (siteUrl != null && siteUrl.isNotEmpty) {
      // dartvel.seo.sitemap: whether to write one at all, which routes to
      // leave out, and what to say about a page that said nothing itself.
      final DVSitemapConfig sitemapConfig =
          dvSitemapConfig(_dartvelSection(root));
      if (sitemapConfig.enabled) _writeSitemapXml(root, web, routes, siteUrl, sitemapConfig);
      File(p.join(web.path, 'robots.txt')).writeAsStringSync(
        // A robots.txt naming a sitemap the build did not write points a
        // crawler at a 404, which is worse than saying nothing.
        dvRobots(siteUrl: siteUrl, sitemap: sitemapConfig.enabled),
      );

      // The stylesheet the sitemap points at. A bare urlset renders as the
      // browser's XML tree view, which says nothing about the site; crawlers
      // ignore XSLT entirely. Written only when absent, so a project that
      // wants its own keeps it.
      final stylesheet = File(p.join(web.path, 'sitemap.xsl'));
      if (sitemapConfig.enabled &&
          !File(p.join(root, 'web', 'sitemap.xsl')).existsSync()) {
        stylesheet.writeAsStringSync(dvSitemapStylesheet(
          siteName: settings['siteName'] as String? ?? baseTitle,
          tagline: dvSeoDescription(settings) ?? '',
          accent: settings['accent'] as String? ?? '#2563EB',
          ink: settings['ink'] as String? ?? '#0B1020',
        ));
      }

      Logger.log('   Wrote $written route pages, sitemap.xml and robots.txt.');
    } else {
      Logger.log('   Wrote $written route pages. Set dartvel.seo.siteUrl for '
          'a sitemap and robots.txt.');
    }
    // Path URLs need the server to answer index.html for a route with no
    // file behind it -- every parameterised route, and anything added since
    // the last build. Dartvel's own copy is rewritten every build, so a fix
    // to the rules reaches a project that has built before; a project's
    // web/.htaccess or web/_headers, or an output copy whose marker line was
    // deleted, is left alone. Outside the siteUrl branch, where it used to
    // be: a site with no siteUrl got no rewrite and every route 404'd.
    dvWriteApacheConfig(web, projectRoot: root);
    dvWriteStaticHostHeaders(web, projectRoot: root);
  }



  /// Where this build serves Studio, or null when it serves none.
  ///
  /// A release or profile build has to ask for Studio; a debug one gets it by
  /// default, which is what makes a new project's Studio work with no
  /// configuration. Profile counts as release: a profile build is something
  /// you hand to somebody. An application that turned Studio off, or whose
  /// mount cannot be one, has none.
  DVAdminMount? _servesStudio(String root) {
    final Object? dartvel = _dartvelSection(root);
    final DVAdminMount admin = dvAdminMount(dartvel, release: _isReleaseBuild());
    if (!admin.enabled || dvStudioRouteMount(dartvel) == null) return null;
    return admin;
  }

  /// Takes Studio's code out of the web root, whose every file is public.
  ///
  /// A web-server build that serves Studio compiled it in as the deferred
  /// library `dartvel_studio`; the parts only it loads go to
  /// build/studio/parts, carried by the binary apart from the web files and
  /// served only to a session with the Studio grant. Any other build must
  /// have none of Studio's code: it was compiled without the define, and a
  /// Studio part in its output is refused rather than published.
  bool _separateStudioCode(String root, String platform) {
    final String web = p.join(root, 'build', 'web');
    final Directory studio = Directory(p.join(root, dvStudioDirectory));
    // What an earlier build left: the separately built Studio app under
    // build/web/__admin, or another build's Studio code and data.
    final Directory legacy = Directory(p.join(web, '__admin'));
    if (legacy.existsSync()) legacy.deleteSync(recursive: true);
    if (studio.existsSync()) studio.deleteSync(recursive: true);

    final File main = File(p.join(web, 'main.dart.js'));
    final bool compiledIn =
        main.existsSync() && dvStudioCompiledIn(main.readAsStringSync());
    // Which wasm modules each deferred import needs, read from the source
    // maps the build asked for, before Studio's parts leave the web root
    // with theirs; then the maps go, for they name the application's files
    // and are no part of the site.
    final File bootstrapFile = File(p.join(web, 'flutter_bootstrap.js'));
    final bool wasmApp = bootstrapFile.existsSync() &&
        dvBuildCompilesToWasm(bootstrapFile.readAsStringSync());
    DVWasmDeferredImports? wasmImports;
    if (wasmApp) {
      wasmImports = dvReadWasmDeferredImports(web);
      _wasmModules = wasmImports.problem == null ? wasmImports.byImport : null;
      if (wasmImports.problem != null) {
        Logger.log('⚠️  WebAssembly: ${wasmImports.problem} Pages load their '
            'modules when shown, without preloading them.');
      } else {
        final int modules = <String>{
          for (final List<String> list in wasmImports.byImport.values) ...list,
        }.length;
        Logger.log('   WebAssembly: $modules deferred module(s) matched to '
            '${wasmImports.byImport.length} deferred import(s).');
      }
      dvRemoveCompilerSourceMaps(web);
    }
    if (platform != 'web-server' || _servesStudio(root) == null) {
      if (compiledIn) {
        Logger.log("❌ Studio's code is in this build, which has no server to "
            'guard it. Only dartvel build web-server carries Studio.');
        return false;
      }
      return true;
    }
    final DVStudioPartsResult parts = dvSplitStudioParts(
      webRoot: web,
      partsRoot: p.join(root, dvStudioPartsDirectory),
    );
    if (parts.problem != null) {
      Logger.log('❌ ${parts.problem}');
      return false;
    }
    Logger.log("   Studio's code: ${parts.parts.length} part(s), carried apart "
        'from the web files and served only to a session with the Studio '
        'grant.');
    // The wasm app carries Studio too. Its own modules go where its dart2js
    // parts went; when nobody can tell which they are, the wasm app is not
    // shipped and every browser runs dart2js.
    if (wasmApp) {
      final List<String>? modules = wasmImports?.problem != null
          ? null
          : dvStudioWasmModules(wasmImports?.byImport ?? const <String, List<String>>{},
              compiledIn: compiledIn);
      if (modules == null) {
        dvDropWasmApp(web);
        _wasmModules = null;
        Logger.log("⚠️  WebAssembly left out of this build: Studio's code "
            'could not be told apart from public code in the wasm app, so '
            'every browser runs dart2js, whose Studio parts are kept back.');
      } else {
        dvMoveStudioWasmModules(
          webRoot: web,
          partsRoot: p.join(root, dvStudioPartsDirectory),
          modules: modules,
        );
        Logger.log("   Studio's wasm code: ${modules.length} module(s), kept "
            'with its parts.');
      }
    }
    return true;
  }

  /// Studio's data, where the binary carries it from: the project graph and
  /// each page's captured structure, which Studio reads through its API.
  ///
  /// Studio itself is routes of the application, already compiled into it by
  /// the web build; nothing here builds or writes a page. Only for
  /// web-server, because that is the target with a server to guard Studio.
  ///
  /// Returns the mount Studio is served at, or null when this build has none
  /// -- which is what the binary carries, so Studio data left by an earlier
  /// build is never mistaken for this one's.
  Future<({bool ok, DVAdminMount? admin})> _writeAdminDashboard(
      String root) async {
    final web = Directory(p.join(root, 'build', 'web'));
    if (!web.existsSync()) return (ok: true, admin: null);

    final DVAdminMount? admin = _servesStudio(root);
    if (admin == null) {
      // Said out loud rather than left as nothing. dartvel build defaults to
      // --profile release, so somebody trying Studio for the first time gets
      // a build without one and nothing telling them why.
      final String problem =
          dvAdminMountProblem(dvAdminMount(_dartvelSection(root), release: false).path) ?? '';
      Logger.log(problem.isNotEmpty
          ? '❌ $problem'
          : '   No Studio in this build. A release build serves one only when '
              'dartvel.admin.enabled says so; --profile development gets it '
              'with no configuration.');
      return (ok: true, admin: null);
    }

    final Object? declaredName = readPubspecYaml(root)?['name'];
    final String appName =
        declaredName is String && declaredName.trim().isNotEmpty
            ? declaredName.trim()
            : 'Dartvel application';

    final DartvelProjectGraph graph = await DartvelProjectGraph.build(
      root: root,
      pkgName: appName,
    );

    final Directory data = Directory(p.join(root, dvStudioDataDirectory))
      ..createSync(recursive: true);
    for (final MapEntry<String, String> file
        in dvStudioData(graph: graph.toJson()).entries) {
      File(p.join(data.path, file.key)).writeAsStringSync(file.value);
    }
    // Each page's captured structure, so Studio opens a compiled page as
    // what it is made of rather than as an empty canvas.
    final int structures = dvCopyPageStructures(
      semantics: p.join(root, '.dart_tool', 'dartvel_semantics'),
      adminRoot: data.path,
    );
    if (structures > 0) {
      Logger.log('   Studio can open $structures compiled pages by their '
          'structure.');
    }

    Logger.log('   Studio at ${admin.path}: pages of the application, served '
        'by the binary to the people granted Studio.access.');
    return (ok: true, admin: admin);
  }

  /// The documentation site this build carries, compiled, or none.
  ///
  /// Off unless `dartvel.docs.enabled` is true, for every application and
  /// every profile: an application deployed by somebody who never read the
  /// option must not acquire a page listing its models and policies because
  /// a framework thought it would be convenient.
  ///
  /// [server] is a web-server build, which carries the site in a section of
  /// its own and serves it at the mount, behind Studio for `access: studio`;
  /// [admin] is the Studio it serves, if any. A static build carries a
  /// public site at its mount and refuses one behind Studio, which a static
  /// host cannot keep. A mount that is not a path, or one an application
  /// page is inside, fails the build naming both.
  Future<({bool ok, DVDocsMount? docs})> _writeDocsSite(
    String root, {
    required bool server,
    required DVAdminMount? admin,
  }) async {
    final web = Directory(p.join(root, 'build', 'web'));
    if (!web.existsSync()) return (ok: true, docs: null);
    // build/web is not emptied between builds, so a site an earlier build
    // carried -- at any mount it had then -- would otherwise ride along in
    // this one, and a web-server build packs everything left in there. Only
    // a directory carrying the docs build's own marker is removed.
    for (final FileSystemEntity entity in web.listSync(followLinks: false)) {
      if (entity is Directory &&
          File(p.join(entity.path, dvDocsMarker)).existsSync()) {
        entity.deleteSync(recursive: true);
      }
    }

    final DVDocsMount docs = dvDocsMount(_dartvelSection(root));
    if (!docs.enabled) return (ok: true, docs: null);

    final String? problem = dvDocsMountProblem(docs.path);
    if (problem != null) {
      Logger.log('❌ dartvel.docs.path: $problem');
      return (ok: false, docs: null);
    }

    final Object? declaredName = readPubspecYaml(root)?['name'];
    final String appName =
        declaredName is String && declaredName.trim().isNotEmpty
            ? declaredName.trim()
            : 'Dartvel application';

    // The application's pages, by the file each is written in, so a refusal
    // names the file to move. The routes the generated router declares that
    // no page file does (the error routes, a config route) are named as the
    // router's.
    final DartvelProjectGraph graph =
        await DartvelProjectGraph.build(root: root, pkgName: appName);
    final Map<String, String> pages = <String, String>{
      for (final String route in _generatedRoutes(root))
        route: 'the generated router',
      for (final DVGraphRoute route in graph.routes) route.path: route.source,
    };
    final String? conflict = dvDocsMountConflict(docs.path, pages);
    if (conflict != null) {
      Logger.log('❌ $conflict');
      return (ok: false, docs: null);
    }

    final ({String? directory, String? problem}) placed = dvDocsPlacement(
      docs,
      server: server,
      studioServed: admin != null && admin.enabled,
    );
    if (placed.problem != null) {
      Logger.log('❌ ${placed.problem}');
      return (ok: false, docs: null);
    }
    final Directory docsRoot = Directory(p.join(web.path, placed.directory!));
    if (docsRoot.existsSync() && docsRoot.listSync().isNotEmpty) {
      // Something of the web build's own is already there -- its assets,
      // its renderer -- and a site written over it would break the app.
      Logger.log('❌ dartvel.docs.path is ${docs.path}, and build/web/'
          '${placed.directory} is already the web build\'s own. Move the '
          'docs with dartvel.docs.path in pubspec.yaml.');
      return (ok: false, docs: null);
    }
    docsRoot.createSync(recursive: true);

    // The document the site draws, and the graph beside it.
    final DVDocsSite site = await DVDocsSite.build(root: root);
    site.writeTo(docsRoot.path);

    Logger.log('   Compiling the documentation site for ${docs.path} '
        '(flutter build web)...');
    final DVDocsBuildResult docsBuild = await dvBuildDocs(
      root: root,
      mount: docs.path,
      docsRoot: docsRoot.path,
      appName: appName,
      run: (String executable, List<String> arguments,
              {String? workingDirectory}) =>
          _processRun(executable, arguments,
              workingDirectory: workingDirectory, runInShell: true),
    );
    for (final String line in docsBuild.lines) {
      Logger.log('   $line');
    }
    if (!docsBuild.ok) return (ok: false, docs: null);

    Logger.log(server
        ? '   Documentation at ${docs.path}, served by the backend '
            '${docs.requiresAuth ? 'to the people granted Studio.access' : 'to anybody'}.'
        : '   Documentation at ${docs.path}, public.');
    return (ok: true, docs: docs);
  }

  /// Whether this build is a release or profile one.
  ///
  /// The admin defaults on in development and off otherwise, so this decides
  /// which default a build gets. Read from the same flags the build mode
  /// comes from rather than guessed, and profile counts as release here: a
  /// profile build is something you hand to somebody.
  bool _isReleaseBuild() =>
      argResults?['profile'] != DVBuildProfile.development.name;

  /// No per-route HTML: the server writes those, which is the point of the
  /// target. The sitemap and robots stay files, because each is one document
  /// that does not vary by request and generating them per fetch would be
  /// work for nothing.
  Future<void> _writeWebServerManifest(String root) async {
    final web = Directory(p.join(root, 'build', 'web'));
    if (!web.existsSync()) return;

    final settings = _dartvelSection(root)['seo'];
    final seo = settings is Map ? settings : const <Object?, Object?>{};
    final siteUrl = seo['siteUrl'] as String?;
    // dartvel.hosts, already refused by generation when it has problems:
    // carried into the manifest for the server, and each sitemap URL is the
    // page's public one.
    final DVHosts hosts = dvHostsConfig(_dartvelSection(root)).hosts;

    // The shell the server renders every page from is the one the static
    // build renders from: cleaned of the template's developer comments and
    // its package-name title, so the two targets answer with the same page.
    final File shellFile = File(p.join(web.path, 'index.html'));
    if (shellFile.existsSync()) {
      shellFile.writeAsStringSync(dvCleanShell(
        shellFile.readAsStringSync(),
        siteName: seo['siteName'] as String? ??
            dvSeoTitle(seo, _packageName(root) ?? 'Dartvel'),
      ));
    }

    final routes = _generatedRoutes(root);
    if (routes.isEmpty) return;

    // Every route's document and, for SSR-first, the app's look for a page the
    // build could not capture (a parameterised route's data document) from
    // the pages it did, so the server lays such a page out in it rather than
    // as a reading column. One layout per route gives both, in isolates
    // (dvRouteDocumentsAndTheme); each used to be laid out twice at once.
    final Stopwatch documentsClock = Stopwatch()..start();
    if (DVSplash.of(root).ssrFirst && shellFile.existsSync()) {
      final ({Map<String, String?> documents, String? theme}) both = await dvRouteDocumentsAndTheme(
          root, routes,
          fonts: dvLayoutFonts(web.path), cache: _documentCache(root));
      _semanticHtml.addAll(both.documents);
      shellFile.writeAsStringSync(dvShellWithSsrFirstTheme(shellFile.readAsStringSync(), both.theme));
    } else {
      await _primeSemanticHtml(root, routes);
    }
    final DVDocumentCache? kept = _documentCache(root);
    _timings.add('documents and theme, on every core', documentsClock.elapsed,
        depth: 1, detail: kept == null || kept.reused == 0 ? null : '${kept.reused} kept, ${kept.computed} laid out');
    final Stopwatch pagesClock = Stopwatch()..start();
    final Map<String, List<String>> routeText = _routeText(root);
    _timings.add('page text from the sources', pagesClock.elapsed, depth: 1);
    pagesClock
      ..reset()
      ..start();
    final Map<String, DVRoutePage> routePages = _routePages(root, routes, hosts: hosts);
    _timings.add('route pages', pagesClock.elapsed, depth: 1);

    // A previous static build in this directory left a file per route, and a
    // server that falls through to a file would serve those instead of the
    // pages it renders. The stale copy shadows the live one, and the symptom
    // is a page that will not update however often it is deployed.
    final present = web
        .listSync(recursive: true)
        .whereType<File>()
        .map((File f) => p.relative(f.path, from: web.path))
        .toList();
    var removed = 0;
    for (final String stale in dvWebServerStaleFiles(present: present)) {
      File(p.join(web.path, stale)).deleteSync();
      removed++;
    }

    File(p.join(web.path, 'dartvel_routes.json')).writeAsStringSync(
      dvWebServerManifest(
        uncached: dvUncachedRoutes(_routerSource(root)),
        federated: dvFederatedRoutes(root),
        // So `streaming: shell` knows which routes it must not answer early.
        guarded: dvGuardedRoutes(_routerSource(root)),
        // Where each guarded route's own guard sent the build's signed-out
        // browser (guard_probe.dart).
        signedOut: dvReadSignedOut(root),
        signIn: dvSignInRouteFrom(_routerSource(root)),
        // The public pass never signs in, so its answers carry no session.
        captureAnswers: dvPublicCaptureAnswers(root)?.readable ?? const <String, Object?>{},
        // The session the guarded pass signed in with, read again as each
        // signed-in visitor (guarded_capture.dart).
        captureSession: dvGuardedRoutes(_routerSource(root)).isEmpty
            ? const <String, Object?>{}
            : dvSignedInCaptureAnswers(root).session,
        redirects: _configuredRedirects(root),
        // dartvel.images, for the server's /_dartvel/image: which widths it
        // may resize to and which hosts it may fetch from.
        images: _imageVariants(root, 'web-server'),
        routes: routes,
        titles: dvRouteTitles(_routerSource(root)),
        text: routeText,
        siteUrl: siteUrl,
        pages: routePages,
        // dartvel.seo, carried so the server can put it back. _writeSeoHead
        // wrote these into the shell a moment ago and rendering a route
        // replaces that whole block -- so a server without them served every
        // page stripped of its description, image and site name.
        site: DVSiteSeo(
          name: seo['siteName'] as String? ??
              dvSeoTitle(seo, _packageName(root) ?? 'Dartvel'),
          description: dvSeoDescription(seo),
          image: seo['image'] as String?,
        ),
        // dartvel.web.server: how page data is waited for, and whether the
        // head goes out ahead of the body.
        server: DVWebServerSettings.parse(
          (_dartvelSection(root)['web'] is Map ? (_dartvelSection(root)['web']! as Map)['server'] : null),
        ),
        hosts: hosts,
      ),
    );

    // What each route loads, keyed by pattern, for the server to name in the
    // head it sends -- the counterpart of the list the static build writes
    // into each page. Not into the shell: it is served for every route, so
    // one route's list would be wrong for all the others.
    final int preloading = dvWriteWebServerPrefetch(
      projectRoot: root,
      webRoot: web.path,
      routerSource: _routerSource(root),
      routes: routes,
      wasmModules: _wasmModules,
    );
    Logger.log('   Preloads: $preloading route(s) name their own code for '
        'the server to send.');

    if (siteUrl != null && siteUrl.isNotEmpty) {
      // dartvel.seo.sitemap: whether to write one at all, which routes to
      // leave out, and what to say about a page that said nothing itself.
      final DVSitemapConfig sitemapConfig =
          dvSitemapConfig(_dartvelSection(root));
      if (sitemapConfig.enabled) {
        File(p.join(web.path, 'sitemap.xml')).writeAsStringSync(dvSitemap(
          routes: routes,
          siteUrl: siteUrl,
          // Sitemap-only: a mount with sitemap: exclude is still answered by
          // the server and still redirected to, and is not advertised here.
          federated: dvFederatedSitemapRoutes(root).keys.toList(),
          guarded: dvGuardedRoutes(_routerSource(root)),
          entries: dvSitemapEntries(_routerSource(root)),
          defaults: sitemapConfig.defaults,
          exclude: sitemapConfig.exclude,
          // dartvel.hosts: each page at its public URL, on the host that
          // owns it. The server answers each host with its own entries.
          publicUrl: hosts.isEmpty ? null : hosts.publicUrl,
        ));
      }
      File(p.join(web.path, 'robots.txt')).writeAsStringSync(
        // A robots.txt naming a sitemap the build did not write points a
        // crawler at a 404, which is worse than saying nothing.
        dvRobots(siteUrl: siteUrl, sitemap: sitemapConfig.enabled),
      );

      // The stylesheet the sitemap points at. A bare urlset renders as the
      // browser's XML tree view, which says nothing about the site; crawlers
      // ignore XSLT entirely. Written only when absent, so a project that
      // wants its own keeps it.
      final stylesheet = File(p.join(web.path, 'sitemap.xsl'));
      if (sitemapConfig.enabled &&
          !File(p.join(root, 'web', 'sitemap.xsl')).existsSync()) {
        stylesheet.writeAsStringSync(dvSitemapStylesheet(
          siteName: seo['siteName'] as String? ??
              dvSeoTitle(seo, _packageName(root) ?? 'Dartvel'),
          tagline: dvSeoDescription(seo) ?? '',
          accent: seo['accent'] as String? ?? '#2563EB',
          ink: seo['ink'] as String? ?? '#0B1020',
        ));
      }

      // Path URLs need the server to answer index.html for a route with no
      // file behind it -- every parameterised route, and anything added since
      // the last build. The generated router's own comment claimed this was
      // written and nothing wrote it, so a build uploaded to Apache answered
      // the host's 404 page.
      // Dartvel's own copy is rewritten every build, so a fix to the rules
      // reaches a project that has built before; a project's web/.htaccess,
      // or an output copy whose marker line was deleted, is left alone.
      dvWriteApacheConfig(web, projectRoot: root);
    }
    Logger.log('   Wrote dartvel_routes.json for ${routes.length} routes; '
        'the server renders each page on request.');
    if (removed > 0) {
      Logger.log('   Removed $removed stale page(s) from an earlier static '
          'build, which would have shadowed the rendered ones.');
    }
  }

  /// The text each route's page contains, written by generation.
  ///
  /// Read rather than derived. An earlier version guessed the source file
  /// from the route name -- `/docs` to `docs.dart` -- and got `/docs` wrong
  /// and `/cloud` not at all, because a route name is not a filename. The
  /// generator has the source in hand and says what it found; generation runs
  /// as part of every build, so this cannot go stale behind a rebuild.
  Map<String, List<String>> _routeText(String root) {
    final file = File(p.join(root, '.dart_tool', 'dartvel_route_text.json'));
    if (!file.existsSync()) return const <String, List<String>>{};
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return const <String, List<String>>{};
      return decoded.map((Object? route, Object? lines) => MapEntry<String, List<String>>(
            '$route',
            (lines as List<Object?>).map((Object? l) => '$l').toList(),
          ));
    } on Object {
      // A half-written manifest is a page without its text, not a failed
      // build.
      return const <String, List<String>>{};
    }
  }

  /// What prerendering captured for a route, if it ran.
  DVPrerenderedMeta? _prerendered(String webDir, String route) {
    final clean = route == '/' ? 'index' : route.substring(1);
    final file = File(p.join(webDir, 'prerender', clean, 'meta.json'));
    if (!file.existsSync()) return null;
    return dvPrerenderedMeta(file.readAsStringSync());
  }

  /// The generated router's source, or empty when there is none.
  String _routerSource(String root) {
    final router =
        File(p.join(root, 'lib', 'dartvel_client', 'router.g.dart'));
    return router.existsSync() ? router.readAsStringSync() : '';
  }

  /// The generated model-page manifest's source, or empty when there is none.
  String _modelPagesSource(String root) {
    final File manifest =
        File(p.join(root, 'lib', 'dartvel_client', 'model_pages.g.dart'));
    return manifest.existsSync() ? manifest.readAsStringSync() : '';
  }

  /// The routes the generator emitted, read from the generated router.
  List<String> _generatedRoutes(String root) {
    final source = _routerSource(root);
    if (source.isEmpty) return const <String>[];
    final pattern = RegExp("path: '([^']+)'");
    return pattern
        .allMatches(source)
        .map((RegExpMatch m) => m.group(1)!)
        .where((String r) => r.startsWith('/'))
        .toSet()
        .toList()
      ..sort();
  }

  /// The `dartvel:` section of pubspec.yaml, or an empty map.
  /// `dartvel.images` from pubspec.yaml, with what this build adds: the width
  /// of each declared image it writes variants of, and on a web-server build
  /// whether the server resizes. Inactive for anything but a web build, and
  /// for one with no declared image and no remote host -- then there is
  /// nothing to hand the application, and it renders exactly as it did.
  DVImageVariants _imageVariants(String root, String platform) {
    if (platform != 'web' && platform != 'web-server') {
      return const DVImageVariants();
    }
    final DVImageVariants declared =
        DVImageVariants.parse(_dartvelSection(root)['images']).variants;
    Object? assets;
    try {
      final Object? doc =
          loadYaml(File(p.join(root, 'pubspec.yaml')).readAsStringSync());
      final Object? flutter = doc is Map ? doc['flutter'] : null;
      assets = flutter is Map ? flutter['assets'] : null;
    } on Object {
      assets = null;
    }
    return dvBuildImageVariants(
      declared: declared,
      assetWidths: dvDeclaredImageWidths(root, assets),
      platform: platform,
    );
  }

  /// Every variant DVImageView can ask for, written into build/web.
  Future<void> _writeStaticImageVariants(String root, String platform) async {
    // Said once per build, here, rather than every time the list is read.
    for (final String problem
        in DVImageVariants.parse(_dartvelSection(root)['images']).problems) {
      Logger.log('   ⚠ $problem');
    }
    final DVImageVariants variants = _imageVariants(root, platform);
    if (variants.assetWidths.isEmpty) return;
    final DVStaticVariantSummary written =
        await dvWriteStaticImageVariantsInParallel(
      projectRoot: root,
      webRoot: p.join(root, 'build', 'web'),
      variants: variants,
      // Kept by the content of each source: build/web starts empty on every
      // build, and an unchanged image is copied rather than made again.
      store: _buildCache.enabled
          ? Directory(p.join(root, '.dart_tool', 'dartvel_image_variants'))
          : null,
    );
    Logger.log('   Image variants: ${written.images} image(s), '
        '${written.written} file(s) written'
        '${written.reused == 0 ? '' : ' (${written.reused} unchanged, reused)'}.');
  }

  /// The fonts the page downloads before its first frame, made as small as
  /// they can be without changing what it draws (web_fonts.dart): variable
  /// faces for redundant static ones, families nothing names dropped, text
  /// fonts subset, all of it WOFF2 under hashed names, Roboto from the SDK.
  ///
  /// Before the capture, so it lays each page out with the fonts the page
  /// will really have.
  Future<void> _optimizeWebFonts(String root) async {
    final Object? web = _dartvelSection(root)['web'];
    final DVWebFontsOptions options =
        DVWebFontsOptions.parse(web is Map ? web['fonts'] : null);
    if (!options.enabled) {
      Logger.log('   fonts: left as Flutter wrote them (dartvel.web.fonts: false).');
      return;
    }
    if (!File(p.join(root, 'build', 'web', 'assets', 'FontManifest.json')).existsSync()) {
      return;
    }
    final String? flutterRoot = dvFlutterRootSync();
    final String? subsetTool =
        flutterRoot == null ? null : dvFontSubsetTool(flutterRoot);
    String? library = dvCliCodecLibrary();
    if (library == null) {
      final host = dvHostServerLibrary();
      library = dvLocateServerLibrary(root, subdir: host.subdir, name: host.name)
          .file
          ?.path;
    }
    final DVNativeCodec? codec =
        library == null ? null : DVNativeCodec.of(DynamicLibrary.open(library));
    final Set<int> project = dvProjectCharacters(root);
    // Studio's pages name fonts as data; they are read wherever they live.
    // Subset and encoded fonts are kept by content for every project on the
    // machine, so a fresh checkout reuses what any earlier build made.
    final Directory? shared = _buildCache.enabled
        ? dvSharedBuildCache('web_fonts', version: dartvelCliVersion)
        : null;
    final Directory? fontCache = !_buildCache.enabled
        ? null
        : shared ?? Directory(p.join(root, '.dart_tool', 'dartvel', 'web_fonts'));
    final Directory studio = Directory(p.join(root, dvStudioDataDirectory));
    final DVWebFontsReport report = await dvOptimizeWebFonts(
      web: Directory(p.join(root, 'build', 'web')),
      characters: dvFontSubsetCharacters(project: project, extra: options.characters),
      required: dvFontSubsetCharacters(
          project: project, extra: options.characters, base: dvFontCoreRanges),
      options: options,
      subsetTool: subsetTool,
      roboto: flutterRoot == null ? null : dvRobotoSource(flutterRoot),
      brotli: codec == null
          ? null
          : (Uint8List bytes) => codec.encode(DVAssetEncoding.br, bytes) ?? bytes,
      texts: <String>[
        if (studio.existsSync())
          for (final FileSystemEntity f in studio.listSync(recursive: true))
            if (f is File && f.path.endsWith('.json'))
              utf8.decode(f.readAsBytesSync(), allowMalformed: true),
      ],
      cache: fontCache,
    );
    if (shared != null) dvTrimSharedBuildCache(shared, maxBytes: 128 * 1024 * 1024);
    for (final String line in report.lines) {
      Logger.log('   $line');
    }
    if (subsetTool == null && report.lines.isNotEmpty) {
      Logger.log('   ⚠ Flutter\'s font-subset was not found, so fonts were not '
          'subset. Run `flutter precache --web` and build again.');
    }
  }

  /// `dartvel.redirects`, with every problem in it reported and left out.
  Map<String, DVConfiguredRedirectDeclaration> _configuredRedirects(String root) {
    final List<String> problems = <String>[];
    final Map<String, DVConfiguredRedirectDeclaration> redirects =
        dvParseRedirects(_dartvelSection(root)['redirects'], problems);
    for (final String problem in problems) {
      Logger.log('⚠️  $problem');
    }
    return redirects;
  }

  Map<Object?, Object?> _dartvelSection(String root) {
    return dvDartvelSection(root).values;
  }

  /// The `dartvel:` map exactly as pubspec.yaml writes it, without the
  /// platform settings copied to both homes: for saying which old keys a
  /// project still uses. Empty for a Dart config.
  Map<Object?, Object?> _rawDartvelSection(String root) {
    final file = File(p.join(root, 'pubspec.yaml'));
    if (!file.existsSync()) return const <Object?, Object?>{};
    try {
      final doc = loadYaml(file.readAsStringSync());
      final Object? section = doc is Map ? doc['dartvel'] : null;
      return section is Map ? section.cast<Object?, Object?>() : const <Object?, Object?>{};
    } on Object {
      return const <Object?, Object?>{};
    }
  }

  String? _packageName(String root) {
    final file = File(p.join(root, 'pubspec.yaml'));
    if (!file.existsSync()) return null;
    try {
      final doc = loadYaml(file.readAsStringSync());
      final name = doc is Map ? doc['name'] : null;
      return name is String ? name : null;
    } on Object {
      return null;
    }
  }

  /// Waits for [proc], killing it if it stops making progress.
  ///
  /// Returns null when the build was killed, having already reported why. A
  /// build that hangs is worse than one that fails: it is indistinguishable
  /// from a slow one, so it runs to whatever cap it was given — a silent
  /// `flutter build macos` once burned 41 minutes and reported nothing.
  Future<int?> _awaitBuild(
    Process proc, {
    required Duration? timeout,
    required String description,
  }) async {
    if (timeout == null) return proc.exitCode;
    try {
      return await proc.exitCode.timeout(timeout);
    } on TimeoutException {
      // SIGKILL rather than SIGTERM: a process wedged on a lock or a pipe is
      // often not responsive to a polite signal, and this one has already had
      // its full allowance.
      proc.kill(ProcessSignal.sigkill);
      Logger.log('');
      Logger.log(
        '❌ $description produced no result within '
        '${timeout.inMinutes} minute(s) and was killed.',
      );
      Logger.log(
        '   Raise or remove the limit with --build-timeout <minutes> '
        '(0 disables it).',
      );
      return null;
    }
  }

  Future<bool> _isPlatformAvailable(String platform) async =>
      isPlatformAvailableOn(platform, Platform.operatingSystem);

  /// Directories added to PATH by an auto-install during this run.
  ///
  /// A tool installed a moment ago is not on the PATH this process inherited,
  /// so without this the build would install a toolchain and then immediately
  /// report it as missing.
  final _installedToolPaths = <String>[];

  /// The release key for the Android build in progress, as the environment
  /// Gradle reads it from; null for every other build.
  Map<String, String>? _androidSigningEnvironment;


  /// Whether [platform]'s embedder bundles a Dart older than Dartvel's floor.
  ///
  /// Returns what to say, or null to carry on. Asked by running the vendor CLI
  /// with `--version`, which every one of them answers because every one of
  /// them wraps Flutter's own.
  ///
  /// A CLI that will not run, times out, or prints something unrecognisable is
  /// not "too old": it is a reason to try the build and let that say what is
  /// wrong, rather than refusing a target here for a formatting change in
  /// somebody else's tool.
  Future<String?> _embedderBelowFloor(
    String platform,
    EmbeddedBuildPlan plan,
  ) async {
    final String executable = plan.executable;
    try {
      final ProcessResult probe = await Process.run(
        executable,
        const <String>['--version'],
        runInShell: true,
        environment: _buildEnvironment,
      ).timeout(const Duration(minutes: 2));
      if (probe.exitCode != 0) return null;
      return dvEmbedderTooOld(
        target: platform,
        executable: executable,
        versionOutput: '${probe.stdout}\n${probe.stderr}',
      );
    } on Object {
      return null;
    }
  }

  /// The environment child processes should see, including anything installed
  /// during this run. Null when nothing was installed, so the child simply
  /// inherits.
  Map<String, String>? get _buildEnvironment {
    if (_installedToolPaths.isEmpty) return null;
    final separator = Platform.isWindows ? ';' : ':';
    final existing = Platform.environment['PATH'] ?? '';
    return <String, String>{
      ...Platform.environment,
      'PATH': <String>[..._installedToolPaths, existing].join(separator),
    };
  }

  /// [_buildEnvironment] plus whatever the embedder itself requires.
  ///
  /// Null only when there is nothing to add, so the child inherits normally.
  Map<String, String>? _environmentFor(EmbeddedBuildPlan plan) {
    if (plan.environment.isEmpty) return _buildEnvironment;
    return <String, String>{
      ...(_buildEnvironment ?? Platform.environment),
      ...plan.environment,
    };
  }

  /// Checks that this host can build [platform] and that its toolchain is
  /// present, installing what it can.
  ///
  /// Returns false when the target should be skipped. Ordering matters: host
  /// support is checked first, because offering to install Xcode on Linux
  /// would be nonsense.
  Future<bool> _preflight(String platform, {bool? autoInstall}) async {
    // Before anything is generated: the web-server build compiles the
    // backend into build/server with dartvel_shelf's library for this host
    // inside it. Without that library the web output still builds, and this
    // says up front that the executable will not be in it.
    if (platform == 'web-server') {
      final host = dvHostServerLibrary();
      final DVServerLibraryLookup lookup = dvLocateServerLibrary(
        _projectRoot,
        subdir: host.subdir,
        name: host.name,
      );
      if (lookup.file == null) {
        Logger.log('');
        Logger.log('⚠️  web-server: build/server will not be written. '
            '${lookup.problem}');
      }
    }

    // A target a package registered answers for its own host.
    final DVBuildTarget? packaged = DVBuildTargets.lookup(platform);
    if (!isPlatformAvailableOn(platform, Platform.operatingSystem) &&
        (packaged != null || !embeddedBuildPlatforms.contains(platform))) {
      Logger.log('');
      Logger.log('🔨 Checking $platform...');
      Logger.log(
        '⚠️  ${Platform.operatingSystem} cannot build $platform. Skipping...',
      );
      return false;
    }

    final home = resolveToolchainHome();
    // A packaged target needs the tools of the free platform it rides on and
    // its own.
    final String? base = packaged?.basePlatform;
    var missing = <ToolRequirement>[
      if (base != null)
        ...missingRequirements(base, isInstalled: isExecutableOnPath, home: home),
      if (packaged == null)
        ...missingRequirements(
          platform,
          isInstalled: isExecutableOnPath,
          home: home,
        )
      else
        ...packaged
            .requirements(home: home, hostOs: Platform.operatingSystem)
            .where((ToolRequirement requirement) =>
                !(requirement.probe?.call() ??
                    isExecutableOnPath(requirement.executable))),
    ];
    if (missing.isEmpty) return true;

    Logger.log('');
    Logger.log('🔎 $platform is missing ${missing.length} required tool(s):');
    for (final requirement in missing) {
      Logger.log('   • ${requirement.name} (${requirement.executable})');
    }

    final isCi = isCiEnvironment(Platform.environment);
    final decision = decideAutoInstall(
      hasMissing: true,
      isCi: isCi,
      autoInstallFlag: autoInstall,
    );

    var shouldInstall = false;
    switch (decision) {
      case AutoInstallDecision.nothingToDo:
        return true;
      case AutoInstallDecision.installWithoutPrompting:
        if (isCi && autoInstall == null) {
          Logger.log('🤖 CI detected; installing without prompting.');
        }
        shouldInstall = true;
      case AutoInstallDecision.prompt:
        shouldInstall = promptForInstall(missing);
      case AutoInstallDecision.declined:
        shouldInstall = false;
    }

    if (shouldInstall) {
      final installed = missing.toList();
      missing = await installRequirements(missing);
      // Make anything installed usable immediately, without a shell restart.
      for (final requirement in installed) {
        if (!missing.contains(requirement) && requirement.pathHint != null) {
          _installedToolPaths.add(requirement.pathHint!);
        }
      }
      if (missing.isEmpty) {
        Logger.log('✅ $platform toolchain ready.');
        return true;
      }
    }

    reportUnresolved(platform, missing);
    Logger.log('⚠️  Skipping $platform.');
    return false;
  }

  Future<bool> _isExecutableAvailable(String executable) async {
    // An absolute path is not a PATH lookup. Fuchsia's embedder is a script
    // inside its own checkout rather than an installed binary, so asking
    // `which` about it is the wrong question — and on Windows `where` answers
    // a different one entirely.
    if (p.isAbsolute(executable)) {
      return File(executable).existsSync();
    }
    try {
      final locator = Platform.isWindows ? 'where' : 'which';
      final result = await Process.run(locator, [executable],
          runInShell: true, environment: _buildEnvironment);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }
}

/// Whether a variant's hooks have run, so `finish` is called exactly once.
class _VariantRun {
  bool prepared = false;
  bool finished = false;
}

/// The [DVBuildTargetContext] a packaged target is handed: the command's own
/// pipeline, behind the interface.
class _TargetContext implements DVBuildTargetContext {
  _TargetContext(this._command, this.projectRoot);

  final BuildCommand _command;

  @override
  final String projectRoot;

  @override
  DVBuildOptions get options => _command._options;

  @override
  String get hostOs => Platform.operatingSystem;

  @override
  String get toolchainHome => resolveToolchainHome();

  @override
  Map<Object?, Object?> get dartvelSection =>
      _command._dartvelSection(projectRoot);

  @override
  Map<String, String>? get environment => _command._buildEnvironment;

  @override
  void log(String line) => Logger.log(line);

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
  }) {
    if (environment == null) {
      return _command._processRun(executable, arguments,
          workingDirectory: workingDirectory ?? projectRoot, runInShell: true);
    }
    return Process.run(executable, arguments,
        workingDirectory: workingDirectory ?? projectRoot,
        environment: <String, String>{
          ...(this.environment ?? Platform.environment),
          ...environment,
        },
        runInShell: true);
  }

  @override
  Future<int?> stream(
    String executable,
    List<String> arguments, {
    required String description,
    String? workingDirectory,
    Map<String, String>? environment,
  }) async {
    final Process process = await Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory ?? projectRoot,
      mode: ProcessStartMode.inheritStdio,
      runInShell: true,
      environment: environment == null
          ? this.environment
          : <String, String>{
              ...(this.environment ?? Platform.environment),
              ...environment,
            },
    );
    return _command._awaitBuild(process,
        timeout: options.timeout, description: description);
  }

  @override
  bool isOnPath(String executable) => _command._isOnPath(executable);

  @override
  bool hasDependency(String package) => hasPubDependency(projectRoot, package);

  @override
  Future<bool> ensureScaffold(String platform) => dvEnsurePlatformScaffold(
        root: projectRoot,
        platform: platform,
        processRun: _command._processRun,
      );

  @override
  Future<DVBuildTargetResult> buildPlatform(
    String platform, {
    DVPlatformVariant? variant,
    DVBuildOptions? options,
  }) {
    final DVBuildOptions use = options ?? this.options;
    return _command._buildPlatform(
      platform,
      use.buildMode,
      target: use.entryPoint,
      splitPerAbi: use.splitPerAbi,
      buildNumber: use.buildNumber,
      buildName: use.buildName,
      obfuscate: use.obfuscate,
      treeShakeIcons: use.treeShakeIcons,
      simulator: use.simulator,
      timeout: use.timeout,
      deviceProfile: use.deviceProfile,
      format: use.format,
      codesign: use.codesign,
      exportOptionsPlist: use.exportOptionsPlist,
      variant: variant,
    );
  }
}

/// A [DVBuildTargetContext] for [root] outside a build, for
/// `dartvel doctor --target`: the options are a release build's defaults.
DVBuildTargetContext dvTargetContextFor(String root) =>
    _TargetContext(BuildCommand(root: root), root);


/// Splits a distribution-format target name into a base platform plus an output
/// format. Non-distribution targets pass through unchanged with a null format.
({String platform, String? format}) normalizeBuildTarget(String target) {
  return switch (target) {
    'sony-elinux-iso' => (platform: 'sony-elinux', format: 'iso'),
    'sony-elinux-img' => (platform: 'sony-elinux', format: 'img'),
    // `tpk` is Tizen's native package format; alias it to the tizen target.
    'tpk' => (platform: 'tizen', format: null),
    _ => (platform: target, format: null),
  };
}

/// Describes how an embedded/television platform is built: which embedder
/// executable to invoke and with which arguments.
class EmbeddedBuildPlan {
  const EmbeddedBuildPlan(
    this.executable,
    this.arguments, {
    this.scaffoldDirectory,
    this.scaffoldArguments = const <String>[],
    this.environment = const <String, String>{},
  });

  final String executable;
  final List<String> arguments;

  /// Variables the embedder requires beyond an inherited environment.
  ///
  /// Vendor embedders are ordinarily configured by being on PATH. Fuchsia's is
  /// not: its scripts locate their own workspace through
  /// `FUCHSIA_EMBEDDER_DIR`, and refuse to run without it. Dartvel installed
  /// that checkout and therefore knows the value, so it sets it rather than
  /// telling the developer to edit a shell profile.
  final Map<String, String> environment;

  /// The platform directory the embedder requires, the way an Android build
  /// requires `android/`. Null when the embedder needs no scaffold.
  final String? scaffoldDirectory;

  /// Generates [scaffoldDirectory] when it is absent.
  final List<String> scaffoldArguments;
}

/// Attaches [platform]'s scaffold requirement to a plan.
EmbeddedBuildPlan _withScaffold(
  String platform,
  String executable,
  List<String> arguments,
) {
  final scaffold = embeddedScaffoldFor(platform);
  return EmbeddedBuildPlan(
    executable,
    arguments,
    scaffoldDirectory: scaffold?.directory,
    scaffoldArguments: scaffold?.arguments ?? const <String>[],
  );
}

/// The embedder scaffold [platform] needs, or null when it needs none.
///
/// These embedders refuse to build a project that has no platform directory —
/// `This project is not configured for <platform>` — and the directory is
/// generated output, not application code, so Dartvel generates it rather
/// than making every developer run the vendor's `create` by hand. The vendor
/// `create` commands write only files that do not already exist, so an
/// existing `pubspec.yaml` or `lib/main.dart` is never clobbered.
({String directory, List<String> arguments})? embeddedScaffoldFor(
  String platform,
) =>
    switch (platform) {
      'tizen' => (
          directory: 'tizen',
          // The default scaffold is C#/.NET; cpp matches the native toolchain.
          arguments: <String>[
            'create',
            '--platforms',
            'tizen',
            '--tizen-language',
            'cpp',
            '.',
          ],
        ),
      'sony-elinux' => (
          directory: 'elinux',
          arguments: <String>['create', '--platforms', 'elinux', '.'],
        ),
      'webos' => (
          directory: 'webos',
          arguments: <String>['create', '--platforms', 'webos', '.'],
        ),
      'tvos' => (
          directory: 'tvos',
          arguments: <String>['create', '--platforms=tvos', '.'],
        ),
      _ => null,
    };

/// [arch] unless [platform] defaults differently and the caller did not ask.
/// An explicit `--arch` always wins.
///
/// sony-elinux defaults to [host] when it is given: its bundle is assembled
/// from the host's own desktop build, which does not cross-compile, so any
/// other default is a refusal.
String resolveEmbeddedArch(String platform, String arch,
        {bool explicit = false, String? host}) =>
    explicit
        ? arch
        : ((platform == 'sony-elinux' ? host : null) ?? arch);

/// How long a build may run before it is treated as stalled.
///
/// Null means no limit. The default is deliberately generous — a clean
/// release build of a large app on a cold cache is genuinely slow — but it is
/// finite, because a build that hangs looks exactly like a slow one and keeps
/// costing until something else stops it.
Duration? parseBuildTimeout(String? minutes) {
  if (minutes == null || minutes.trim().isEmpty) {
    return const Duration(minutes: 45);
  }
  final parsed = int.tryParse(minutes.trim());
  if (parsed == null || parsed < 0) {
    throw FormatException(
      'A --build-timeout is a whole number of minutes, or 0 to disable it.',
      minutes,
    );
  }
  return parsed == 0 ? null : Duration(minutes: parsed);
}

/// The directory Dartvel-managed toolchains are installed under.
String resolveToolchainHome() =>
    Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '';

/// Resolves the embedder invocation for an embedded platform, or `null` if the
/// platform is not an embedded target. `iso`/`img` packaging builds the same
/// bundle; the packaging step is handled separately by the caller.
EmbeddedBuildPlan? resolveEmbeddedBuildPlan({
  required String platform,
  required String buildMode,
  required String arch,
  String? deviceProfile,
  String? target,
  String? appPath,
  String? toolchainHome,
  bool simulator = false,
}) {
  switch (platform) {
    case 'tizen':
      final args = <String>['build', 'tpk', buildMode];
      if (target != null) args.addAll(<String>['--target', target]);
      if (deviceProfile != null) {
        args.addAll(<String>['--device-profile', deviceProfile]);
      }
      return _withScaffold(
          'tizen', 'flutter-tizen', List<String>.unmodifiable(args));
    case 'sony-elinux':
      // No external embedder command any more.
      //
      // flutter-elinux is pinned to Flutter 3.29.3 and upstream has not
      // committed since 2025-07-09, so driving the build through it makes the
      // target permanently unbuildable at Dartvel's floor. A release bundle is
      // assembled instead: the desktop release build supplies the app, the
      // assets and the AOT library, and Sony's artifacts supply the embedder
      // and the engine. See build/elinux_bundle.dart.
      return null;
    case 'webos':
      final args = <String>['build', 'webos', buildMode];
      if (target != null) args.addAll(<String>['--target', target]);
      if (deviceProfile != null) {
        args.addAll(<String>['--device-profile', deviceProfile]);
      }
      return _withScaffold(
          'webos', 'flutter-webos', List<String>.unmodifiable(args));
    case 'tvos':
      // Device builds are AOT and require a configured Xcode signing team.
      // --simulator is the unsigned path, and the embedder accepts it only
      // with a debug build.
      //
      // Its own flag rather than --device-profile simulator, which is what
      // it used to be: a device profile is a section of pubspec.yaml, and
      // overloading the option meant the check that a profile is declared
      // refused a tvOS build for a reason that read as a mistake in the
      // project rather than as two features sharing one flag.
      final args = <String>[
        'build',
        'tvos',
        simulator ? '--debug' : buildMode,
        if (simulator) '--simulator',
        // tvOS presents itself to Flutter as iOS — there is no
        // TargetPlatform.tvOS — so a running app reports `Platform: ios` and,
        // being a wide screen, `Device: tablet`. A screenshot from a tvOS
        // simulator showed exactly that.
        //
        // Nothing at run time can tell the difference, so the build states it.
        // DARTVEL_PLATFORM is the override DVPlatform already consults, and
        // getting this wrong is not cosmetic: an application branching on
        // deviceType takes the touch path on a device driven by a remote.
        '--dart-define=DARTVEL_PLATFORM=tvos',
      ];
      if (target != null) args.addAll(<String>['--target', target]);
      return _withScaffold(
          'tvos', 'flutter-tvos', List<String>.unmodifiable(args));
    default:
      return null;
  }
}

List<String> resolveFlutterBuildArguments({
  required String platform,
  required String buildMode,
  String? target,
  bool splitPerAbi = false,
  String? buildNumber,
  String? buildName,
  bool obfuscate = false,
  bool treeShakeIcons = false,
  String? deviceProfile,
  DVImageVariants? imageVariants,
  bool simulator = false,
  String? format,
  bool codesign = true,
  String? exportOptionsPlist,
  bool studio = false,
  bool wasm = false,
  bool deprecatedJsInterop = false,
  String? androidArch,
}) {
  final bool bundle = platform == 'android' && format == 'aab';
  final bool ipa = platform == 'ios' && format == 'ipa';
  final command = switch (platform) {
    'android' when bundle => 'appbundle',
    'ios' when ipa => 'ipa',
    'android' || 'fireos' => 'apk',
    // The same Flutter web build. What differs is what Dartvel writes beside
    // it afterwards: a manifest rather than a file per route.
    'web-server' => 'web',
    _ => platform,
  };
  final args = <String>['build', command, buildMode];

  if (target != null) {
    args.addAll(<String>['--target', target]);
  }

  if (buildNumber != null) {
    args.addAll(<String>['--build-number', buildNumber]);
  }

  if (buildName != null) {
    args.addAll(<String>['--build-name', buildName]);
  }

  if (obfuscate && command != 'web') {
    args.add('--obfuscate');
    args.addAll(<String>['--split-debug-info', 'build/debug-info']);
  }

  if (treeShakeIcons) {
    args.add('--tree-shake-icons');
  }

  // The selected device profile, for DVDeviceProfiles.selected: display
  // names and the kiosk override are per profile, and nothing at run time
  // can tell which machine the build is on.
  if (deviceProfile != null && deviceProfile.isNotEmpty) {
    args.add('--dart-define=DARTVEL_DEVICE_PROFILE=$deviceProfile');
  }

  // What the build wrote and whether a server resizes, for DVImageView: it
  // can find out neither at run time, and asking for a variant nobody wrote
  // is a 404 for every image on the page. Web only -- variants are files a
  // web host serves -- and only when there are some.
  if (command == 'web' && imageVariants != null && imageVariants.isActive) {
    args.add('--dart-define=DARTVEL_IMAGES=${imageVariants.toDartDefine()}');
  }

  // A web-server build ships inside the binary whose generated server keeps
  // the accounts. The page cannot tell what served it, so the build says so,
  // and DV.Auth signs in there rather than through a development provider
  // that checks passwords in the browser tab.
  if (platform == 'web-server') {
    args.add('--dart-define=DARTVEL_WEB_SERVER=true');
  }

  // Studio's routes, compiled into the application only where the server
  // that guards them is part of the build. A static export has no server,
  // so it never carries Studio, whatever it is asked.
  if (platform == 'web-server' && studio) {
    args.add('--dart-define=$dvStudioDefine=true');
  }

  // dartvel.web.renderer: wasm. Flutter writes the dart2wasm and skwasm app
  // beside the dart2js and CanvasKit one, and flutter.js picks per browser.
  if (command == 'web' && wasm) {
    args.add('--wasm');
    // Flutter's own deferred loading: each page's code is modules of its
    // own beside main.dart.wasm. Never with --web-content-hash, which
    // Flutter refuses with it. Source maps say which libraries each module
    // holds, which is how the build tells which modules each page and
    // Studio need (wasm_deferred.dart); they are deleted from the site once
    // read.
    args.add('--enable-wasm-deferred-loading');
    args.add('--source-maps');
  }

  // dartvel.web.deprecatedJsInterop: dart2js refuses dart:html, dart:js and
  // dart:js_util as dart2wasm does, unless the application allows them.
  // Flutter passes it to dart2js only; it has no effect on the wasm app.
  if (command == 'web' && !deprecatedJsInterop) {
    args.add('--no-deprecated-js-interop');
  }

  if (platform == 'android' && splitPerAbi && !bundle) {
    args.add('--split-per-abi');
  }
  // `--arch` on an Android build: that ABI alone. Flutter otherwise compiles
  // the app ahead of time once per ABI (arm, arm64, x64) whether or not the
  // build was asked for all three; the one asked for comes out the same.
  if (androidArch != null && (command == 'apk' || command == 'appbundle')) {
    args.addAll(<String>['--target-platform', 'android-$androidArch']);
  }
  if (ipa) {
    // Signed the way the project's Xcode signing is configured, or as the
    // export options say. Unsigned, Flutter stops at the archive.
    if (!codesign) args.add('--no-codesign');
    if (exportOptionsPlist != null) {
      args.addAll(<String>['--export-options-plist', exportOptionsPlist]);
    }
  } else if (platform == 'ios') {
    // A simulator app is never signed; a device build is built unsigned and
    // signed where it is distributed.
    args.add(simulator ? '--simulator' : '--no-codesign');
  }

  return List<String>.unmodifiable(args);
}

/// Why [format] and the signing options cannot build [platform], or null.
///
/// `aab` and `ipa` are packages for a store, so each belongs to one target;
/// an IPA for a simulator is refused because no store takes one; and signing
/// options with nothing to sign would be accepted and ignored.
String? dvPackageFormatProblem({
  required String platform,
  String? format,
  bool simulator = false,
  bool? codesign,
  String? exportOptionsPlist,
}) {
  if (format == 'aab' && platform != 'android') {
    return '--format aab is an Android App Bundle; build it with dartvel build android --format aab.';
  }
  if (format == 'ipa' && platform != 'ios') {
    return '--format ipa is an iOS package; build it with dartvel build ios --format ipa.';
  }
  if (format == 'ipa' && simulator) {
    return 'An IPA is for a device and a store, and --simulator builds for neither. Leave one out.';
  }
  if (format != 'ipa' && (codesign != null || exportOptionsPlist != null)) {
    return '--codesign and --export-options-plist sign an IPA, and only dartvel build ios --format ipa makes one.';
  }
  return null;
}

/// Where Flutter writes a store package, relative to the project, or null
/// for a build that is not one.
String? dvPackageOutput({
  required String platform,
  required String? format,
  required String buildMode,
  bool codesign = true,
}) {
  if (platform == 'android' && format == 'aab') {
    return 'build/app/outputs/bundle/${buildMode.replaceFirst('--', '')}';
  }
  if (platform == 'ios' && format == 'ipa') {
    return codesign ? 'build/ios/ipa' : 'build/ios/archive';
  }
  return null;
}

/// What a failed `dartvel routes` said, for the build to show before it
/// stops: all of stderr, and stdout without the convention warnings a
/// successful run prints too, cut to the last 40 lines, where the error is.
List<String> generationFailureDetail(ProcessResult result) {
  List<String> linesOf(Object? output) => '$output'
      .split('\n')
      .map((String line) => line.trimRight())
      .where((String line) => line.isNotEmpty && line != 'Running build hooks...')
      .toList();
  final List<String> lines = <String>[
    ...linesOf(result.stdout).where((String line) => !line.contains('DV-CONV')),
    ...linesOf(result.stderr),
  ];
  return lines.length <= 40 ? lines : lines.sublist(lines.length - 40);
}

/// A route's last segment as words: `/pricing-plans` is "Pricing plans",
/// and `/` is "Home".
String dvRouteLabel(String route) {
  final Iterable<String> parts = route.split('/').where((String s) => s.isNotEmpty);
  if (parts.isEmpty) return 'Home';
  final String last = parts.last.replaceAll('-', ' ').replaceAll('_', ' ');
  return last[0].toUpperCase() + last.substring(1);
}

/// The title of a page that declares none: its route's label and the
/// site's title, joined by " | ". The page's <title> and its social card
/// both use it, so the two never disagree.
String dvRouteFallbackTitle(String route, String baseTitle) =>
    '${dvRouteLabel(route)} | $baseTitle';
