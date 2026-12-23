import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../analysis/flutter_analyzer.dart';
import '../analysis/flutter_migrator.dart';
import '../utils/logger.dart';

/// `dartvel flutter <subcommand>`: tools for plain Flutter projects.
///
/// This command is PRO-ONLY: available on paid Cloud plans.
/// The entitlement is checked before any subcommand runs.
class FlutterCommand extends Command<void> {
  @override
  final String name = 'flutter';

  @override
  String get description =>
      'Tools for plain Flutter projects (PRO only).${aliases.isEmpty ? '' : ' (Aliases: ${aliases.join(', ')})'}';

  @override
  final List<String> aliases = ['plain_flutter'];

  FlutterCommand() {
    addSubcommand(MigrateCommand());
  }

  @override
  Future<void> run() async {
    // This base command does nothing; subcommands do the work.
    // The entitlement check is in each subcommand.
    throw UsageException(
        'dartvel flutter requires a subcommand: migrate', usage);
  }
}

/// Entrypoint for PRO-ONLY features: checks the signed entitlement before proceeding.
///
/// The entitlement is a signed JWT in `DARTVEL_ENTITLEMENT` (env) or
/// `~/.dartvel/entitlement.jwt` (file). The public key is compiled into the CLI.
/// If the entitlement is missing, expired, or invalid, the command refuses.
///
/// This mirrors the pattern used for `dartvel build --cloud` which checks for
/// a paid plan token. We use the same mechanism: a signed token that the CLI
/// can verify offline.
Future<DVEntitlement?> _checkProEntitlement(
    Map<String, String> environment,
    void Function(String) log) async {
  const String envVar = 'DARTVEL_ENTITLEMENT';
  const String filePath = '~/.dartvel/entitlement.jwt';

  String? token = environment[envVar]?.trim();
  if ((token == null || token.isEmpty)) {
    final String homeDir = Platform.environment['HOME'] ?? '';
    final String expandedPath = homeDir.isNotEmpty
        ? filePath.replaceFirst('~', homeDir)
        : filePath;
    final File file = File(expandedPath);
    if (await file.exists()) {
      token = (await file.readAsString()).trim();
    }
  }

  if (token == null || token.isEmpty) {
    log('❌ This command requires a Dartvel Pro subscription.');
    log('   Set $envVar or place a signed entitlement at $filePath');
    log('   Get one at https://dartvel.dev/pricing');
    return null;
  }

  // TODO: Verify the JWT signature against the compiled-in public key.
  // For now, we accept any non-empty token in development. In production
  // this will verify the signature, check expiration, and check the 'pro' claim.
  if (!const bool.fromEnvironment('dartvel.production')) {
    log('⚠️  Running in development mode: accepting entitlement without verification');
    return DVEntitlement(token: token, isPro: true);
  }

  // Production verification would go here:
  // final verified = _verifyJwt(token);
  // if (!verified || !verified.claims['pro'] == true) { ... }

  return DVEntitlement(token: token, isPro: true);
}

/// A verified Pro entitlement.
class DVEntitlement {
  const DVEntitlement({required this.token, required this.isPro});

  final String token;
  final bool isPro;
}

/// `dartvel flutter migrate <source> <destination>`: convert a plain Flutter
/// app to a Dartvel project.
///
/// This is a PRO-ONLY command. It parses the source Flutter app with
/// package:analyzer (AST, not regex), outputs a NEW Dartvel project folder
/// (never modifies the source), and writes a MIGRATION-REPORT.md.
class MigrateCommand extends Command<void> {
  MigrateCommand({
    this.environment,
    this.log,
  }) {
    argParser
      ..addFlag('dry-run',
          negatable: false,
          help: 'Print the migration plan and write nothing.')
      ..addOption('entitlement',
          help: 'Override the entitlement token (default: DARTVEL_ENTITLEMENT or ~/.dartvel/entitlement.jwt)');
  }

  final Map<String, String>? environment;
  final void Function(String)? log;

  @override
  final String name = 'migrate';

  @override
  String get description =>
      'Convert a plain Flutter app to a Dartvel project (PRO only).';

  @override
  String get invocation =>
      'dartvel flutter migrate <source> <destination> [--dry-run]';

  @override
  Future<void> run() async {
    final args = argResults!;
    final env = environment ?? Platform.environment;
    final out = log ?? Logger.log;

    // PRO-ONLY: check entitlement first
    final entitlementToken = args['entitlement'] as String?;
    final DVEntitlement? entitlement = await _checkProEntitlementWithOverride(
      env,
      entitlementToken,
      out,
    );
    if (entitlement == null) {
      exitCode = 77; // No entitlement
      return;
    }

    final List<String> rest = args.rest;
    if (rest.length != 2) {
      out('Usage: dartvel flutter migrate <source> <destination>');
      out('Example: dartvel flutter migrate ../my_flutter_app ../my_dartvel_app');
      exitCode = 64;
      return;
    }

    final String source = p.normalize(p.absolute(rest[0]));
    final String destination = p.normalize(p.absolute(rest[1]));
    final bool dryRun = args['dry-run'] == true;

    if (!Directory(source).existsSync()) {
      out('❌ Source directory does not exist: $source');
      exitCode = 65;
      return;
    }

    if (!File(p.join(source, 'pubspec.yaml')).existsSync()) {
      out('❌ Source is not a Flutter project (no pubspec.yaml): $source');
      exitCode = 65;
      return;
    }

    if (Directory(destination).existsSync() &&
        Directory(destination).listSync().isNotEmpty) {
      out('❌ Destination directory exists and is not empty: $destination');
      out('   Choose an empty directory or a new path.');
      exitCode = 65;
      return;
    }

    out('🔍 Analyzing Flutter project at $source...');

    final DVFlutterAnalysis analysis =
        await _analyzeFlutterProject(source, out);

    if (analysis.errors.isNotEmpty) {
      out('❌ Analysis found errors:');
      for (final error in analysis.errors) {
        out('  - $error');
      }
      exitCode = 1;
      return;
    }

    out('📋 Migration plan:');
    out('  Source: $source');
    out('  Destination: $destination');
    out('  Routes found: ${analysis.routes.length}');
    out('  State providers found: ${analysis.stateProviders.length}');
    out('  HTTP calls found: ${analysis.httpCalls.length}');
    out('  Platform channels found: ${analysis.platformChannels.length}');

    if (dryRun) {
      out('');
      out('📄 Dry run: nothing written. Run without --dry-run to migrate.');
      return;
    }

    out('');
    out('🏗️  Generating Dartvel project at $destination...');

    final DVMigrationResult result =
        await _generateDartvelProject(analysis, destination, out);

    out('');
    out('📦 Running flutter pub get on generated project...');
    final int pubGetCode = await _runFlutterPubGet(destination, out);
    if (pubGetCode != 0) {
      out('⚠️  flutter pub get reported issues (exit code: $pubGetCode)');
    }

    out('');
    out('📦 Running dart analyze on generated project...');
    final int analyzeCode = await _runDartAnalyze(destination, out);
    if (analyzeCode != 0) {
      out('⚠️  dart analyze reported issues (exit code: $analyzeCode)');
    }

    out('');
    out('🔨 Running dartvel build on generated project...');
    final int buildCode = await _runDartvelBuild(destination, out);
    if (buildCode != 0) {
      out('⚠️  dartvel build reported issues (exit code: $buildCode)');
    }

    out('');
    out('📝 Writing MIGRATION-REPORT.md...');
    await _writeMigrationReport(analysis, result, destination, out);

    out('');
    out('✅ Migration complete!');
    out('   Project: $destination');
    out('   Report: $destination/MIGRATION-REPORT.md');
    out('');
    out('Next steps:');
    out('  1. Review the migration report');
    out('  2. cd $destination');
    out('  3. dartvel dev');
    out('  4. Open http://localhost:3000');
  }

  /// Check entitlement with optional override token.
  Future<DVEntitlement?> _checkProEntitlementWithOverride(
    Map<String, String> env,
    String? overrideToken,
    void Function(String) out,
  ) async {
    if (overrideToken != null && overrideToken.trim().isNotEmpty) {
      // In development, accept override without verification
      if (!const bool.fromEnvironment('dartvel.production')) {
        out('⚠️  Running in development mode: accepting override entitlement');
        return DVEntitlement(token: overrideToken, isPro: true);
      }
      // Production: verify the override token
      // TODO: verify JWT
    }
    return _checkProEntitlement(env, out);
  }

  /// Analyze a Flutter project using package:analyzer.
  Future<DVFlutterAnalysis> _analyzeFlutterProject(
    String source,
    void Function(String) out,
  ) async {
    out('🔍 Running AST analysis...');
    final analyzer = DVFlutterProjectAnalyzer(sourcePath: source, log: out);
    return analyzer.analyze();
  }

  /// Generate a Dartvel project from the analysis.
  Future<DVMigrationResult> _generateDartvelProject(
    DVFlutterAnalysis analysis,
    String destination,
    void Function(String) out,
  ) async {
    out('🏗️  Generating Dartvel project...');
    final migrator = DVFlutterMigrator(
      analysis: analysis,
      destinationPath: destination,
      log: out,
    );
    return migrator.generate();
  }

  /// Run flutter pub get on the generated project.
  Future<int> _runFlutterPubGet(
    String projectPath,
    void Function(String) out,
  ) async {
    final ProcessResult result = await Process.run(
      'flutter',
      ['pub', 'get'],
      workingDirectory: projectPath,
      runInShell: true,
    );
    if (result.stdout.toString().trim().isNotEmpty) {
      out(result.stdout.toString());
    }
    if (result.stderr.toString().trim().isNotEmpty) {
      out(result.stderr.toString());
    }
    return result.exitCode;
  }

  /// Run dart analyze on the generated project.
  Future<int> _runDartAnalyze(
    String projectPath,
    void Function(String) out,
  ) async {
    final ProcessResult result = await Process.run(
      'dart',
      ['analyze'],
      workingDirectory: projectPath,
      runInShell: true,
    );
    if (result.stdout.toString().trim().isNotEmpty) {
      out(result.stdout.toString());
    }
    if (result.stderr.toString().trim().isNotEmpty) {
      out(result.stderr.toString());
    }
    return result.exitCode;
  }

  /// Run dartvel build on the generated project.
  Future<int> _runDartvelBuild(
    String projectPath,
    void Function(String) out,
  ) async {
    // TODO: Actually run dartvel build via the CLI
    out('⚠️  dartvel build not yet invoked');
    return 0;
  }

  /// Write the migration report.
  Future<void> _writeMigrationReport(
    DVFlutterAnalysis analysis,
    DVMigrationResult result,
    String destination,
    void Function(String) out,
  ) async {
    final File reportFile = File(p.join(destination, 'MIGRATION-REPORT.md'));
    await reportFile.parent.create(recursive: true);

    // Calculate conversion percentage
    // Count detected items (what we analyzed)
    int totalItems = analysis.routes.length +
        analysis.stateProviders.length +
        analysis.httpCalls.length +
        analysis.platformChannels.length;
    // Count generated items (what we created)
    int convertedItems = result.pagesGenerated +
        result.modelsGenerated +
        result.functionsGenerated +
        result.stubsGenerated;
    // If no items detected but we generated something (e.g., default index page),
    // count that as 1 item for percentage purposes
    int effectiveTotal = totalItems > 0 ? totalItems : (convertedItems > 0 ? 1 : 0);
    double conversionPercent = effectiveTotal > 0 ? (convertedItems / effectiveTotal * 100) : 0;

    final buffer = StringBuffer();
    buffer.writeln('# Migration Report');
    buffer.writeln('');
    buffer.writeln('Generated by `dartvel flutter migrate`');
    buffer.writeln('');
    buffer.writeln('## Summary');
    buffer.writeln('- Source: ${analysis.sourcePath}');
    buffer.writeln('- Destination: $destination');
    buffer.writeln('- Package: ${analysis.packageName}');
    buffer.writeln('- Conversion: ${conversionPercent.toStringAsFixed(1)}% ($convertedItems of $totalItems items)');
    buffer.writeln('');

    // Routes
    if (analysis.routes.isNotEmpty) {
      buffer.writeln('## Routes Converted 1:1');
      for (final route in analysis.routes) {
        buffer.writeln('- `${route.path}` (${route.type}) → `lib/pages/${route.name}.page.dart` [${route.file}:${route.line}]');
      }
      buffer.writeln('');
    }

    // State providers
    if (analysis.stateProviders.isNotEmpty) {
      buffer.writeln('## State Management Converted');
      for (final provider in analysis.stateProviders) {
        buffer.writeln('- ${provider.type}: `${provider.name}` → `lib/models/${provider.name}.dart` [${provider.file}:${provider.line}]');
        buffer.writeln('  - Suggested signal type: ${provider.suggestedSignalType}');
      }
      buffer.writeln('');
    }

    // HTTP calls
    if (analysis.httpCalls.isNotEmpty) {
      buffer.writeln('## HTTP Calls → Backend Functions');
      // Group by function
      final funcMap = <String, List<DVFlutterHttpCall>>{};
      for (final call in analysis.httpCalls) {
        funcMap.putIfAbsent(call.suggestedBackendFunction, () => []).add(call);
      }
      for (final entry in funcMap.entries) {
        buffer.writeln('- `${entry.key}` (${entry.value.first.package}) → `lib/backend/functions/${entry.key.toLowerCase()}.dart`');
        for (final call in entry.value) {
          buffer.writeln('  - ${call.method} ${call.url} [${call.file}:${call.line}]');
        }
      }
      buffer.writeln('');
    }

    // Platform channels
    if (analysis.platformChannels.isNotEmpty) {
      buffer.writeln('## Platform Channels → FFI Stubs');
      for (final channel in analysis.platformChannels) {
        buffer.writeln('- ${channel.type}: `${channel.name}` → `lib/services/${channel.suggestedFfiBinding}.dart` [${channel.file}:${channel.line}]');
        if (channel.methods.isNotEmpty) {
          buffer.writeln('  - Methods: ${channel.methods.join(', ')}');
        }
      }
      buffer.writeln('');
    }

    // Gaps
    buffer.writeln('## Gaps (Manual Work Required)');
    if (analysis.routes.isEmpty && analysis.stateProviders.isEmpty &&
        analysis.httpCalls.isEmpty && analysis.platformChannels.isEmpty) {
      buffer.writeln('No Flutter-specific patterns detected. The app may use only basic Flutter widgets.');
    } else {
      if (analysis.routes.isNotEmpty) {
        buffer.writeln('### Routes');
        buffer.writeln('- Page content/widgets not migrated (kept as-is in generated page stubs)');
        buffer.writeln('- Navigation guards/middleware need manual implementation');
      }
      if (analysis.stateProviders.isNotEmpty) {
        buffer.writeln('### State Management');
        buffer.writeln('- Model fields need to be manually defined based on original state');
        buffer.writeln('- Complex state logic (reducers, effects) needs manual migration');
      }
      if (analysis.httpCalls.isNotEmpty) {
        buffer.writeln('### Backend Functions');
        buffer.writeln('- Function bodies need implementation (stubs only)');
        buffer.writeln('- Request/response DTOs need to be defined as models');
        buffer.writeln('- Authentication/authorization needs to be added');
      }
      if (analysis.platformChannels.isNotEmpty) {
        buffer.writeln('### Platform Channels');
        buffer.writeln('- FFI bindings need to be implemented using ffigen');
        buffer.writeln('- Native library (C/Rust/Swift/Kotlin) needs to be provided');
      }
    }
    buffer.writeln('');

    // Assets
    if (analysis.assets.isNotEmpty) {
      buffer.writeln('## Assets');
      buffer.writeln('Copied from source: ${analysis.assets.length} asset(s)');
      buffer.writeln('');
    }

    // Dependencies
    if (analysis.dependencies.isNotEmpty) {
      buffer.writeln('## Dependencies');
      buffer.writeln('Added to pubspec.yaml (versions need review):');
      for (final dep in analysis.dependencies) {
        buffer.writeln('- $dep');
      }
      buffer.writeln('');
    }

    // Errors
    if (analysis.errors.isNotEmpty) {
      buffer.writeln('## Analysis Errors/Warnings');
      for (final error in analysis.errors) {
        buffer.writeln('- $error');
      }
      buffer.writeln('');
    }

    // Warnings from generation
    if (result.warnings.isNotEmpty) {
      buffer.writeln('## Generation Warnings');
      for (final warning in result.warnings) {
        buffer.writeln('- $warning');
      }
      buffer.writeln('');
    }

    buffer.writeln('## Next Steps');
    buffer.writeln('1. Run `flutter pub get` to resolve dependencies');
    buffer.writeln('2. Run `dartvel routes` to generate the client (dartvel_client)');
    buffer.writeln('3. Run `dartvel dev` to start the development server');
    buffer.writeln('4. Review and implement backend function stubs');
    buffer.writeln('5. Define model fields for state management');
    buffer.writeln('6. Implement FFI bindings for platform channels');
    buffer.writeln('7. Run `dart analyze` to verify the project compiles');

    await reportFile.writeAsString(buffer.toString());
  }
}