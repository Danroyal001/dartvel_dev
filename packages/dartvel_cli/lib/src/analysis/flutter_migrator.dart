/// Generates a Dartvel project from a Flutter project analysis.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

import 'flutter_analyzer.dart';

/// Result of generating a Dartvel project.
class DVMigrationResult {
  const DVMigrationResult({
    required this.destinationPath,
    required this.pagesGenerated,
    required this.modelsGenerated,
    required this.functionsGenerated,
    required this.stubsGenerated,
    required this.warnings,
  });

  final String destinationPath;
  final int pagesGenerated;
  final int modelsGenerated;
  final int functionsGenerated;
  final int stubsGenerated;
  final List<String> warnings;
}

/// Generates a Dartvel project from a Flutter analysis.
class DVFlutterMigrator {
  DVFlutterMigrator({
    required this.analysis,
    required this.destinationPath,
    this.log,
  });

  final DVFlutterAnalysis analysis;
  final String destinationPath;
  final void Function(String)? log;

  /// Generate the Dartvel project.
  Future<DVMigrationResult> generate() async {
    final warnings = <String>[];
    int pagesGenerated = 0;
    int modelsGenerated = 0;
    int functionsGenerated = 0;
    int stubsGenerated = 0;

    log?.call('Creating project structure...');
    _createProjectStructure();

    log?.call('Generating pubspec.yaml...');
    _generatePubspec(warnings);

    log?.call('Generating main.dart...');
    _generateMainDart();

    log?.call('Generating routes/pages...');
    pagesGenerated = _generatePages(warnings);

    log?.call('Generating state signals...');
    modelsGenerated = _generateStateSignals(warnings);

    log?.call('Generating backend functions...');
    functionsGenerated = _generateBackendFunctions(warnings);

    log?.call('Generating platform channel stubs...');
    stubsGenerated = _generatePlatformStubs(warnings);

    log?.call('Copying assets...');
    _copyAssets(warnings);

    log?.call('Generating .gitignore...');
    _generateGitignore();

    log?.call('Generating analysis_options.yaml...');
    _generateAnalysisOptions();

    log?.call('Generating README.md...');
    _generateReadme();

    return DVMigrationResult(
      destinationPath: destinationPath,
      pagesGenerated: pagesGenerated,
      modelsGenerated: modelsGenerated,
      functionsGenerated: functionsGenerated,
      stubsGenerated: stubsGenerated,
      warnings: warnings,
    );
  }

  void _createProjectStructure() {
    final dirs = [
      'lib/pages',
      'lib/models',
      'lib/backend/functions',
      'lib/components',
      'lib/services',
      'assets',
      '.dartvel',
      'test',
    ];

    for (final dir in dirs) {
      Directory(p.join(destinationPath, dir)).createSync(recursive: true);
    }
  }

  void _generatePubspec(List<String> warnings) {
    final sourcePubspecPath = p.join(analysis.sourcePath, 'pubspec.yaml');
    String sourcePubspec = '';
    if (File(sourcePubspecPath).existsSync()) {
      sourcePubspec = File(sourcePubspecPath).readAsStringSync();
    }

    // Extract name from source pubspec
    String packageName = analysis.packageName;
    if (packageName.isEmpty) {
      packageName = p.basename(analysis.sourcePath);
    }

    // Build dependencies - start with Dartvel deps, add source deps
    final dependencies = <String>[
      'flutter:',
      '  sdk: flutter',
      'go_router: ^14.2.0',
      'dartvel_core: ^0.11.5',
      'dartvel_shelf: ^0.11.5',
      'dartvel_flutter: ^0.11.5',
    ];

    // Add source dependencies (excluding flutter, dartvel packages)
    for (final dep in analysis.dependencies) {
      if (!dep.startsWith('flutter') &&
          !dep.startsWith('dartvel') &&
          !dep.startsWith('go_router')) {
        dependencies.add('$dep: ^1.0.0'); // Version placeholder
        warnings.add('Dependency version for "$dep" is a placeholder - update in pubspec.yaml');
      }
    }

    final pubspecContent = '''name: $packageName
description: Migrated from plain Flutter app
publish_to: "none"
version: 0.0.1

environment:
  sdk: ">=3.13.0 <4.0.0"

dependencies:
${dependencies.map((d) => '  $d').join('\n')}

dev_dependencies:
  flutter_test:
    sdk: flutter
  lints: ^4.0.0
  dartvel_cli: ^0.11.5

flutter:
  uses-material-design: true
${analysis.assets.isNotEmpty ? '''  assets:
${analysis.assets.map((a) => '    - $a').join('\n')}''' : ''}

dartvel:
  backendHost: 0.0.0.0
  backendPort: 3000
  devBackendHost: http://localhost:3000
  prodBackendHost: https://api.example.com
  pagesDir: lib/pages
  backendDir: lib/backend
  apiBasePath: /api
  envFiles: [.env, .env.local]
  plugins: []

  transitions:
    default: fade
    durationMs: 200
    curve: easeInOut

  webSeoDefaults:
    siteName: $packageName
    defaultTitle: Welcome
    defaultDescription: A Dartvel application (migrated from Flutter)
''';

    File(p.join(destinationPath, 'pubspec.yaml')).writeAsStringSync(pubspecContent);
  }

  void _generateMainDart() {
    final content = '''import 'package:flutter/material.dart';
import 'dartvel_client/dartvel_client.dart';

void main() {
  runApp(createDartvelApp());
}

Widget createDartvelApp() {
  return MaterialApp.router(
    title: 'Dartvel App',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
      useMaterial3: true,
    ),
    routerConfig: createDartvelRouter(),
  );
}
''';
    File(p.join(destinationPath, 'lib/main.dart')).writeAsStringSync(content);
  }

  int _generatePages(List<String> warnings) {
    int count = 0;

    // Generate a page for each route
    for (final route in analysis.routes) {
      final pageName = _toPascalCase(route.name);
      if (pageName.isEmpty) continue;

      final pageContent = '''import 'package:flutter/widgets.dart';
import 'dartvel_client/dartvel_client.dart';

@DVPage(path: '${route.path}', title: '${_toTitleCase(route.name)}')
@pragma('vm:entry-point')
Widget ${pageName}Page(BuildContext context) {
  return DVBox.list([
    DVText('${_toTitleCase(route.name)} Page')
      .fontSize(24)
      .fontWeight(FontWeight.w600)
      .margin(const EdgeInsets.all(16)),
    DVText('Migrated from Flutter route: ${route.path}')
      .color(Colors.grey[600])
      .margin(const EdgeInsets.symmetric(horizontal: 16)),
  ]);
}
''';

      final pagePath = p.join(destinationPath, 'lib/pages', '${route.name}.page.dart');
      File(pagePath).writeAsStringSync(pageContent);
      count++;
    }

    // If no routes found, generate a default index page
    if (count == 0) {
      final pageContent = '''import 'package:flutter/widgets.dart';
import 'dartvel_client/dartvel_client.dart';

@DVPage(path: '/', title: 'Home')
@pragma('vm:entry-point')
Widget IndexPage(BuildContext context) {
  return DVBox.list([
    DVText('Welcome to Dartvel!')
      .fontSize(24)
      .fontWeight(FontWeight.w600)
      .margin(const EdgeInsets.all(16)),
    DVText('Your Flutter app has been migrated.')
      .color(Colors.grey[600])
      .margin(const EdgeInsets.symmetric(horizontal: 16)),
  ]);
}
''';
      File(p.join(destinationPath, 'lib/pages/index.page.dart')).writeAsStringSync(pageContent);
      count++;
    }

    return count;
  }

  int _generateStateSignals(List<String> warnings) {
    int count = 0;

    // Generate a model/signal file for each state provider
    for (final provider in analysis.stateProviders) {
      final modelName = _toPascalCase(provider.name);
      if (modelName.isEmpty) continue;

      final signalType = _mapSignalType(provider.suggestedSignalType);
      final modelContent = '''import 'package:dartvel_core/dartvel.dart';

/// Migrated from ${provider.type} state: ${provider.name}
/// Source: ${provider.file}:${provider.line}
/// Suggested signal type: ${provider.suggestedSignalType}

class $modelName extends DVModel {
  const $modelName({
    // Add fields based on the original state
  });

  /// Access as a signal: context.signal($modelName)
  static $modelName get signal => DV.global<$modelName>() ?? const $modelName();
}
''';

      final modelPath = p.join(destinationPath, 'lib/models', '${provider.name}.dart');
      File(modelPath).writeAsStringSync(modelContent);
      count++;
    }

    return count;
  }

  int _generateBackendFunctions(List<String> warnings) {
    int count = 0;

    // Group HTTP calls by suggested function name
    final functions = <String, List<DVFlutterHttpCall>>{};
    for (final call in analysis.httpCalls) {
      functions.putIfAbsent(call.suggestedBackendFunction, () => []).add(call);
    }

    for (final entry in functions.entries) {
      final funcName = entry.key;
      final calls = entry.value;

      if (funcName.isEmpty) continue;

      final firstCall = calls.first;
      final method = firstCall.method;
      final url = firstCall.url;

      final funcContent = '''import 'dartvel_core/dartvel.dart';

/// Migrated from HTTP ${firstCall.method} call to ${firstCall.url}
/// Source: ${firstCall.file}:${firstCall.line}
/// Package: ${firstCall.package}
///
/// TODO: Implement the backend logic. This is a stub generated from Flutter HTTP calls.
@DVBackendFunction(method: '$method', path: '/api/${funcName.toLowerCase()}')
Future<DVResponse> ${funcName}(DVContext context) async {
  // TODO: Implement based on original call:
  // ${calls.map((c) => '${c.method} ${c.url}').join('\n  // ')}
  
  return DVResponse.json({'status': 'not_implemented', 'message': 'Migrated from Flutter HTTP call'});
}
''';

      final funcPath = p.join(destinationPath, 'lib/backend/functions', '${funcName.toLowerCase()}.dart');
      File(funcPath).writeAsStringSync(funcContent);
      count++;
    }

    return count;
  }

  int _generatePlatformStubs(List<String> warnings) {
    int count = 0;

    for (final channel in analysis.platformChannels) {
      final stubName = channel.suggestedFfiBinding;
      if (stubName.isEmpty) continue;

      final stubContent = '''import 'dart:async';
import 'dart:ffi';
import 'dart:io';

/// Migrated from Flutter platform channel: ${channel.name} (${channel.type})
/// Source: ${channel.file}:${channel.line}
/// Methods: ${channel.methods.join(', ')}
///
/// TODO: Implement FFI bindings for native platform APIs.
/// This is a stub - you need to:
/// 1. Add the native library to your project
/// 2. Use ffigen to generate Dart bindings
/// 3. Implement the actual native calls

class ${_toPascalCase(stubName)} {
  static const String _channelName = '${channel.name}';
  
  // TODO: Add FFI bindings using ffigen
  // static final DynamicLibrary _lib = Platform.isAndroid
  //     ? DynamicLibrary.open('libnative.so')
  //     : DynamicLibrary.process();

${channel.methods.map((m) => '''  /// Migrated from channel.invokeMethod('$m')
  Future<dynamic> ${m}([Map<String, dynamic>? args]) async {
    // TODO: Implement FFI call
    throw UnimplementedError('FFI binding for $m not implemented');
  }
''').join('\n')}

  // Alternative: Use Dart's platform channels for now (not recommended for Dartvel)
  // static const MethodChannel _channel = MethodChannel(_channelName);
  // 
  // ${channel.methods.map((m) => '''Future<dynamic> ${m}([Map<String, dynamic>? args]) async {
  //   return _channel.invokeMethod('$m', args);
  // }''').join('\n  ')}
}
''';

      final stubPath = p.join(destinationPath, 'lib/services', '${stubName}.dart');
      File(stubPath).writeAsStringSync(stubContent);
      count++;
    }

    return count;
  }

  void _copyAssets(List<String> warnings) {
    final sourceAssetsDir = Directory(p.join(analysis.sourcePath, 'assets'));
    if (sourceAssetsDir.existsSync()) {
      final destAssetsDir = Directory(p.join(destinationPath, 'assets'));
      _copyDirectory(sourceAssetsDir, destAssetsDir);
    }
  }

  void _copyDirectory(Directory source, Directory dest) {
    if (!dest.existsSync()) {
      dest.createSync(recursive: true);
    }

    for (final entity in source.listSync()) {
      final destPath = p.join(dest.path, p.basename(entity.path));
      if (entity is File) {
        entity.copySync(destPath);
      } else if (entity is Directory) {
        _copyDirectory(entity, Directory(destPath));
      }
    }
  }

  void _generateGitignore() {
    final content = '''# Dartvel
build/
.dartvel/
*.dartvel/

# Flutter
.dart_tool/
.flutter-plugins
.flutter-plugins-dependencies
.packages
.pub-cache/
pubspec.lock

# IDE
.idea/
.vscode/
*.iml

# OS
.DS_Store
Thumbs.db

# Environment
.env
.env.local
''';
    File(p.join(destinationPath, '.gitignore')).writeAsStringSync(content);
  }

  void _generateAnalysisOptions() {
    final content = '''include: package:lints/recommended.yaml

analyzer:
  exclude:
    - build/**
    - .dartvel/**
    - lib/dartvel_client/**
''';
    File(p.join(destinationPath, 'analysis_options.yaml')).writeAsStringSync(content);
  }

  void _generateReadme() {
    final content = '''# ${analysis.packageName}

This Dartvel project was migrated from a plain Flutter application.

## Migration Report

See [MIGRATION-REPORT.md](MIGRATION-REPORT.md) for details on what was converted.

## Getting Started

1. Review the migration report
2. Run `flutter pub get`
3. Run `dartvel dev`
4. Open http://localhost:3000

## Generated Structure

- **lib/pages/** - Migrated Flutter routes as Dartvel pages
- **lib/models/** - Migrated state management as Dartvel signals/models
- **lib/backend/functions/** - HTTP calls converted to backend functions
- **lib/services/** - Platform channel FFI stubs
- **assets/** - Copied from original Flutter app

## Notes

- This is a starting point - review and customize the generated code
- Backend functions need implementation
- Platform channel stubs need FFI bindings
- State models need fields added based on original app
''';
    File(p.join(destinationPath, 'README.md')).writeAsStringSync(content);
  }

  // Helper methods
  String _toPascalCase(String input) {
    if (input.isEmpty) return '';
    return input
        .split(RegExp(r'[^a-zA-Z0-9]+'))
        .where((s) => s.isNotEmpty)
        .map((s) => s[0].toUpperCase() + s.substring(1).toLowerCase())
        .join();
  }

  String _toTitleCase(String input) {
    if (input.isEmpty) return '';
    return input
        .split(RegExp(r'[^a-zA-Z0-9]+'))
        .where((s) => s.isNotEmpty)
        .map((s) => s[0].toUpperCase() + s.substring(1).toLowerCase())
        .join(' ');
  }

  String _mapSignalType(String suggestedType) {
    if (suggestedType.contains('Riverpod') || suggestedType.contains('riverpod')) {
      return 'DV.global';
    }
    if (suggestedType.contains('Bloc')) {
      return 'context.signal (Stream)';
    }
    if (suggestedType.contains('Listenable') || suggestedType.contains('ChangeNotifier')) {
      return 'context.signal (Listenable)';
    }
    if (suggestedType.contains('ValueListenable') || suggestedType.contains('ValueNotifier')) {
      return 'context.signal (ValueListenable)';
    }
    return 'context.signal';
  }
}