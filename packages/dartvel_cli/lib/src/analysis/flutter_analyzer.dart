/// Analyzer for plain Flutter projects.
///
/// Uses a combination of simple AST parsing (where available) and
/// regex-based extraction to find:
/// - Routes (MaterialApp, go_router, Navigator)
/// - State management (Provider, Riverpod, ValueNotifier, Bloc)
/// - HTTP calls (http, dio)
/// - Platform channels (MethodChannel, EventChannel, BasicMessageChannel)
/// - Dependencies and assets
library;

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Result of analyzing a Flutter project.
class DVFlutterAnalysis {
  const DVFlutterAnalysis({
    required this.sourcePath,
    required this.routes,
    required this.stateProviders,
    required this.httpCalls,
    required this.platformChannels,
    required this.dependencies,
    required this.assets,
    required this.errors,
    required this.packageName,
  });

  final String sourcePath;
  final String packageName;
  final List<DVFlutterRoute> routes;
  final List<DVFlutterStateProvider> stateProviders;
  final List<DVFlutterHttpCall> httpCalls;
  final List<DVFlutterPlatformChannel> platformChannels;
  final List<String> dependencies;
  final List<String> assets;
  final List<String> errors;
}

/// A route found in the Flutter app.
class DVFlutterRoute {
  const DVFlutterRoute({
    required this.name,
    required this.path,
    required this.file,
    required this.line,
    required this.type, // 'material', 'go_router', 'navigator'
    this.parameters = const <String>[],
  });

  final String name;
  final String path;
  final String file;
  final int line;
  final String type;
  final List<String> parameters;
}

/// A state management provider found in the Flutter app.
class DVFlutterStateProvider {
  const DVFlutterStateProvider({
    required this.type, // 'provider', 'riverpod', 'value_notifier', 'bloc', 'change_notifier'
    required this.name,
    required this.file,
    required this.line,
    required this.suggestedSignalType,
    this.generics = const <String>[],
  });

  final String type;
  final String name;
  final String file;
  final int line;
  final String suggestedSignalType;
  final List<String> generics;
}

/// An HTTP call (http/dio) found in the Flutter app.
class DVFlutterHttpCall {
  const DVFlutterHttpCall({
    required this.method,
    required this.url,
    required this.file,
    required this.line,
    required this.suggestedBackendFunction,
    this.package = 'unknown', // 'http', 'dio'
  });

  final String method;
  final String url;
  final String file;
  final int line;
  final String suggestedBackendFunction;
  final String package;
}

/// A platform channel (MethodChannel/EventChannel) found in the Flutter app.
class DVFlutterPlatformChannel {
  const DVFlutterPlatformChannel({
    required this.name,
    required this.type, // 'MethodChannel', 'EventChannel', 'BasicMessageChannel'
    required this.file,
    required this.line,
    required this.suggestedFfiBinding,
    this.methods = const <String>[],
  });

  final String name;
  final String type;
  final String file;
  final int line;
  final String suggestedFfiBinding;
  final List<String> methods;
}

/// Analyzes a plain Flutter project.
class DVFlutterProjectAnalyzer {
  DVFlutterProjectAnalyzer({
    required this.sourcePath,
    this.log,
  });

  final String sourcePath;
  final void Function(String)? log;

  /// Analyze the Flutter project and return the analysis result.
  Future<DVFlutterAnalysis> analyze() async {
    final errors = <String>[];
    final routes = <DVFlutterRoute>[];
    final stateProviders = <DVFlutterStateProvider>[];
    final httpCalls = <DVFlutterHttpCall>[];
    final platformChannels = <DVFlutterPlatformChannel>[];
    final dependencies = <String>[];
    final assets = <String>[];

    // Parse pubspec.yaml for dependencies and assets
    final pubspecPath = p.join(sourcePath, 'pubspec.yaml');
    if (File(pubspecPath).existsSync()) {
      _parsePubspec(pubspecPath, dependencies, assets, errors);
    }

    // Analyze all Dart files in lib/
    final libDir = Directory(p.join(sourcePath, 'lib'));
    if (!libDir.existsSync()) {
      errors.add('No lib/ directory found');
      return DVFlutterAnalysis(
        sourcePath: sourcePath,
        packageName: _getPackageName(pubspecPath),
        routes: routes,
        stateProviders: stateProviders,
        httpCalls: httpCalls,
        platformChannels: platformChannels,
        dependencies: dependencies,
        assets: assets,
        errors: errors,
      );
    }

    final dartFiles = libDir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

    log?.call('Analyzing ${dartFiles.length} Dart files...');

    for (final file in dartFiles) {
      try {
        _analyzeFile(file, routes, stateProviders, httpCalls, platformChannels, errors);
      } catch (e) {
        errors.add('Failed to analyze ${file.path}: $e');
      }
    }

    return DVFlutterAnalysis(
      sourcePath: sourcePath,
      packageName: _getPackageName(pubspecPath),
      routes: routes,
      stateProviders: stateProviders,
      httpCalls: httpCalls,
      platformChannels: platformChannels,
      dependencies: dependencies,
      assets: assets,
      errors: errors,
    );
  }

  String _getPackageName(String pubspecPath) {
    try {
      final content = File(pubspecPath).readAsStringSync();
      final lines = content.split('\n');
      for (final line in lines) {
        final trimmed = line.trim();
        if (trimmed.startsWith('name:')) {
          return trimmed.substring(5).trim();
        }
      }
    } catch (_) {}
    return p.basename(sourcePath);
  }

  void _parsePubspec(
      String pubspecPath,
      List<String> dependencies,
      List<String> assets,
      List<String> errors) {
    try {
      final content = File(pubspecPath).readAsStringSync();
      // Simple YAML parsing for dependencies and assets
      bool inDependencies = false;
      bool inAssets = false;
      bool inFlutter = false;

      for (final line in content.split('\n')) {
        final trimmed = line.trim();
        if (trimmed.startsWith('dependencies:')) {
          inDependencies = true;
          inAssets = false;
          inFlutter = false;
          continue;
        }
        if (trimmed.startsWith('dev_dependencies:')) {
          inDependencies = false;
          continue;
        }
        // Only treat as top-level flutter: if it's at column 0 (no leading whitespace)
        if (trimmed.startsWith('flutter:') && !line.startsWith(' ') && !line.startsWith('\t')) {
          inFlutter = true;
          inDependencies = false;
          continue;
        }
        if (inFlutter && trimmed.startsWith('assets:')) {
          inAssets = true;
          continue;
        }
        if (inFlutter && trimmed.startsWith('uses-material-design:')) {
          inAssets = false;
          continue;
        }
        if (inDependencies && trimmed.isNotEmpty && !trimmed.startsWith('#')) {
          final depName = trimmed.split(':').first.trim();
          // Skip 'flutter:' (SDK) and 'sdk:' (version specifier)
          if (depName.isNotEmpty && 
              !depName.startsWith('flutter') && 
              depName != 'sdk') {
            dependencies.add(depName);
          }
        }
        if (inAssets && trimmed.startsWith('- ')) {
          assets.add(trimmed.substring(2).trim());
          continue;
        }
        // Reset flags on new top-level keys (check original line, not trimmed)
        if (!line.startsWith(' ') && !line.startsWith('\t') && !line.startsWith('-')) {
          if (!trimmed.startsWith('dependencies:') &&
              !trimmed.startsWith('dev_dependencies:') &&
              !(trimmed.startsWith('flutter:') && !line.startsWith(' ') && !line.startsWith('\t'))) {
            inDependencies = false;
            inAssets = false;
            inFlutter = false;
          }
        }
      }
    } catch (e) {
      errors.add('Failed to parse pubspec.yaml: $e');
    }
  }

  void _analyzeFile(
      File file,
      List<DVFlutterRoute> routes,
      List<DVFlutterStateProvider> stateProviders,
      List<DVFlutterHttpCall> httpCalls,
      List<DVFlutterPlatformChannel> platformChannels,
      List<String> errors) {
    final content = file.readAsStringSync();
    final lines = content.split('\n');
    final relativePath = p.relative(file.path, from: sourcePath);

    // First, extract multi-line patterns (like GoRoute in a list)
    _extractGoRouteRoutesMultiLine(content, relativePath, routes);

    // Extract MaterialApp routes from entire content (handles multi-line routes map)
    _extractMaterialAppRoutesFromContent(content, relativePath, routes);

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lineNumber = i + 1;

      // Extract MaterialApp routes: routes: { '/path': ... } (single line)
      _extractMaterialAppRoutes(line, lineNumber, relativePath, routes);

      // Extract Navigator.pushNamed calls
      _extractNavigatorRoutes(line, lineNumber, relativePath, routes);

      // Extract platform channels (MethodChannel, EventChannel, BasicMessageChannel)
      _extractPlatformChannels(line, lineNumber, relativePath, platformChannels);

      // Extract state management (Provider, Riverpod, ValueNotifier, Bloc)
      _extractStateManagement(line, lineNumber, relativePath, stateProviders);
    }

    // Extract HTTP calls from entire content (handles multi-line calls)
    _extractHttpCallsFromContent(content, relativePath, httpCalls);
  }

  void _extractGoRouteRoutesMultiLine(
      String content, String filePath, List<DVFlutterRoute> routes) {
    // Match GoRoute(path: '/path', ...) across multiple lines
    // The regex looks for GoRoute( path: "path" [name: "name"] ... )
    // using dotAll to match across lines
    final regex = RegExp(
        r'GoRoute\s*\(\s*path\s*:\s*"([^"]+)"[^\)]*\)',
        dotAll: true);
    for (final match in regex.allMatches(content)) {
      final path = match.group(1)!;
      // Try to extract name as well
      String? name;
      final nameMatch = RegExp(r'name\s*:\s*"([^"]+)"').firstMatch(match.group(0)!);
      if (nameMatch != null) {
        name = nameMatch.group(1);
      }
      // Find line number
      final beforeMatch = content.substring(0, match.start);
      final lineNumber = beforeMatch.split('\n').length;

      routes.add(DVFlutterRoute(
        name: name ?? _routeNameFromPath(path),
        path: path,
        file: filePath,
        line: lineNumber,
        type: 'go_router',
        parameters: _extractPathParameters(path),
      ));
    }
    // Also check for single quotes
    final regex2 = RegExp(
        r"GoRoute\s*\(\s*path\s*:\s*'([^']+)'[^\)]*\)",
        dotAll: true);
    for (final match in regex2.allMatches(content)) {
      final path = match.group(1)!;
      String? name;
      final nameMatch = RegExp(r"name\s*:\s*'([^']+)'").firstMatch(match.group(0)!);
      if (nameMatch != null) {
        name = nameMatch.group(1);
      }
      final beforeMatch = content.substring(0, match.start);
      final lineNumber = beforeMatch.split('\n').length;

      routes.add(DVFlutterRoute(
        name: name ?? _routeNameFromPath(path),
        path: path,
        file: filePath,
        line: lineNumber,
        type: 'go_router',
        parameters: _extractPathParameters(path),
      ));
    }
  }

  void _extractMaterialAppRoutes(
      String line, int lineNumber, String filePath, List<DVFlutterRoute> routes) {
    // Match routes: { '/path': ... } or routes: {'/path': ...} on single line
    final routesRegex = RegExp(r'routes\s*:\s*\{([^}]+)\}');
    final match = routesRegex.firstMatch(line);
    if (match != null) {
      final routesContent = match.group(1)!;
      // Extract string keys from the map (double quotes)
      final pathRegex = RegExp(r'"([^"]+)"\s*:');
      for (final pathMatch in pathRegex.allMatches(routesContent)) {
        final path = pathMatch.group(1)!;
        routes.add(DVFlutterRoute(
          name: _routeNameFromPath(path),
          path: path,
          file: filePath,
          line: lineNumber,
          type: 'material',
        ));
      }
      // Also check for single quotes
      final pathRegex2 = RegExp(r"'([^']+)'\s*:");
      for (final pathMatch in pathRegex2.allMatches(routesContent)) {
        final path = pathMatch.group(1)!;
        routes.add(DVFlutterRoute(
          name: _routeNameFromPath(path),
          path: path,
          file: filePath,
          line: lineNumber,
          type: 'material',
        ));
      }
    }
  }

  /// Extract MaterialApp routes from entire file content (handles multi-line routes map)
  void _extractMaterialAppRoutesFromContent(
      String content, String filePath, List<DVFlutterRoute> routes) {
    // Match routes: { ... } across multiple lines
    final routesRegex = RegExp(r'routes\s*:\s*\{([\s\S]*?)\}', dotAll: true);
    final matches = routesRegex.allMatches(content);
    for (final match in matches) {
      final routesContent = match.group(1)!;
      // Find line number
      final beforeMatch = content.substring(0, match.start);
      final lineNumber = beforeMatch.split('\n').length;

      // Extract string keys from the map (double quotes)
      final pathRegex = RegExp(r'"([^"]+)"\s*:');
      for (final pathMatch in pathRegex.allMatches(routesContent)) {
        final path = pathMatch.group(1)!;
        routes.add(DVFlutterRoute(
          name: _routeNameFromPath(path),
          path: path,
          file: filePath,
          line: lineNumber,
          type: 'material',
        ));
      }
      // Also check for single quotes
      final pathRegex2 = RegExp(r"'([^']+)'\s*:");
      for (final pathMatch in pathRegex2.allMatches(routesContent)) {
        final path = pathMatch.group(1)!;
        routes.add(DVFlutterRoute(
          name: _routeNameFromPath(path),
          path: path,
          file: filePath,
          line: lineNumber,
          type: 'material',
        ));
      }
    }
  }

  void _extractNavigatorRoutes(
      String line, int lineNumber, String filePath, List<DVFlutterRoute> routes) {
    // Match Navigator.pushNamed(context, '/route') or pushReplacementNamed, etc.
    // Double quotes
    final regex = RegExp(
        r'Navigator\.(pushNamed|pushReplacementNamed|pushAndRemoveUntil|popAndPushNamed)\s*\(\s*[^,]+,\s*"([^"]+)"');
    final matches = regex.allMatches(line);
    for (final match in matches) {
      final routeName = match.group(2)!;
      routes.add(DVFlutterRoute(
        name: _routeNameFromPath(routeName),
        path: routeName.startsWith('/') ? routeName : '/$routeName',
        file: filePath,
        line: lineNumber,
        type: 'navigator',
      ));
    }
    // Single quotes
    final regex2 = RegExp(
        r"Navigator\.(pushNamed|pushReplacementNamed|pushAndRemoveUntil|popAndPushNamed)\s*\(\s*[^,]+,\s*'([^']+)'");
    for (final match in regex2.allMatches(line)) {
      final routeName = match.group(2)!;
      routes.add(DVFlutterRoute(
        name: _routeNameFromPath(routeName),
        path: routeName.startsWith('/') ? routeName : '/$routeName',
        file: filePath,
        line: lineNumber,
        type: 'navigator',
      ));
    }
  }

  void _extractHttpCalls(
      String line, int lineNumber, String filePath, List<DVFlutterHttpCall> httpCalls) {
    // Match http.get('url'), http.post('url'), dio.get('url'), etc. - double quotes
    // Also match http.get(Uri.parse('url'))
    final regex = RegExp(
        r'(?:http|dio|Http|Dio)\.(get|post|put|patch|delete|head|options)\s*\(\s*(?:Uri\.parse\s*\()?\s*"([^"]+)"',
        caseSensitive: false);
    final matches = regex.allMatches(line);
    for (final match in matches) {
      final method = match.group(1)!.toUpperCase();
      final url = match.group(2)!;

      // Determine package
      String package = 'http';
      if (line.toLowerCase().contains('dio')) {
        package = 'dio';
      }

      httpCalls.add(DVFlutterHttpCall(
        method: method,
        url: url,
        file: filePath,
        line: lineNumber,
        suggestedBackendFunction: _suggestBackendFunctionName(method, url),
        package: package,
      ));
    }
    // Single quotes
    final regex2 = RegExp(
        r"(?:http|dio|Http|Dio)\.(get|post|put|patch|delete|head|options)\s*\(\s*(?:Uri\.parse\s*\()?\s*'([^']+)'",
        caseSensitive: false);
    for (final match in regex2.allMatches(line)) {
      final method = match.group(1)!.toUpperCase();
      final url = match.group(2)!;

      String package = 'http';
      if (line.toLowerCase().contains('dio')) {
        package = 'dio';
      }

      httpCalls.add(DVFlutterHttpCall(
        method: method,
        url: url,
        file: filePath,
        line: lineNumber,
        suggestedBackendFunction: _suggestBackendFunctionName(method, url),
        package: package,
      ));
    }

    // Also match client.get('url') where client is a Dio or http.Client - double quotes
    final clientRegex = RegExp(
        r'\w+\.(get|post|put|patch|delete|head|options)\s*\(\s*"([^"]+)"',
        caseSensitive: false);
    for (final match in clientRegex.allMatches(line)) {
      if (regex.hasMatch(line) || regex2.hasMatch(line)) continue;
      final method = match.group(1)!.toUpperCase();
      final url = match.group(2)!;
      if (url.startsWith('http://') || url.startsWith('https://') || url.startsWith('/')) {
        httpCalls.add(DVFlutterHttpCall(
          method: method,
          url: url,
          file: filePath,
          line: lineNumber,
          suggestedBackendFunction: _suggestBackendFunctionName(method, url),
          package: 'unknown',
        ));
      }
    }
    // Single quotes
    final clientRegex2 = RegExp(
        r"\w+\.(get|post|put|patch|delete|head|options)\s*\(\s*'([^']+)'",
        caseSensitive: false);
    for (final match in clientRegex2.allMatches(line)) {
      if (regex.hasMatch(line) || regex2.hasMatch(line)) continue;
      final method = match.group(1)!.toUpperCase();
      final url = match.group(2)!;
      if (url.startsWith('http://') || url.startsWith('https://') || url.startsWith('/')) {
        httpCalls.add(DVFlutterHttpCall(
          method: method,
          url: url,
          file: filePath,
          line: lineNumber,
          suggestedBackendFunction: _suggestBackendFunctionName(method, url),
          package: 'unknown',
        ));
      }
    }
  }

  /// Extract HTTP calls from entire file content (handles multi-line calls)
  void _extractHttpCallsFromContent(
      String content, String filePath, List<DVFlutterHttpCall> httpCalls) {
    // Match http.get('url'), http.post('url'), dio.get('url'), etc. - double quotes
    // Also match http.get(Uri.parse('url')) across multiple lines
    final regex = RegExp(
        r'(?:http|dio|Http|Dio)\.(get|post|put|patch|delete|head|options)\s*\(\s*(?:Uri\.parse\s*\()?\s*"([^"]+)"',
        caseSensitive: false, dotAll: true);
    final matches = regex.allMatches(content);
    for (final match in matches) {
      final method = match.group(1)!.toUpperCase();
      final url = match.group(2)!;

      // Find line number
      final beforeMatch = content.substring(0, match.start);
      final lineNumber = beforeMatch.split('\n').length;

      // Determine package
      String package = 'http';
      if (match.group(0)!.toLowerCase().contains('dio')) {
        package = 'dio';
      }

      httpCalls.add(DVFlutterHttpCall(
        method: method,
        url: url,
        file: filePath,
        line: lineNumber,
        suggestedBackendFunction: _suggestBackendFunctionName(method, url),
        package: package,
      ));
    }
    // Single quotes
    final regex2 = RegExp(
        r"(?:http|dio|Http|Dio)\.(get|post|put|patch|delete|head|options)\s*\(\s*(?:Uri\.parse\s*\()?\s*'([^']+)'",
        caseSensitive: false, dotAll: true);
    for (final match in regex2.allMatches(content)) {
      final method = match.group(1)!.toUpperCase();
      final url = match.group(2)!;

      // Find line number
      final beforeMatch = content.substring(0, match.start);
      final lineNumber = beforeMatch.split('\n').length;

      String package = 'http';
      if (match.group(0)!.toLowerCase().contains('dio')) {
        package = 'dio';
      }

      httpCalls.add(DVFlutterHttpCall(
        method: method,
        url: url,
        file: filePath,
        line: lineNumber,
        suggestedBackendFunction: _suggestBackendFunctionName(method, url),
        package: package,
      ));
    }
  }

  void _extractPlatformChannels(
      String line, int lineNumber, String filePath, List<DVFlutterPlatformChannel> channels) {
    // Match MethodChannel('name'), EventChannel('name'), BasicMessageChannel('name') - double quotes
    final creationRegex = RegExp(
        r'(MethodChannel|EventChannel|BasicMessageChannel)\s*\(\s*"([^"]+)"');
    for (final match in creationRegex.allMatches(line)) {
      final type = match.group(1)!;
      final name = match.group(2)!;
      channels.add(DVFlutterPlatformChannel(
        name: name,
        type: type,
        file: filePath,
        line: lineNumber,
        suggestedFfiBinding: _suggestFfiBindingForChannel(type, name),
      ));
    }
    // Single quotes
    final creationRegex2 = RegExp(
        r"(MethodChannel|EventChannel|BasicMessageChannel)\s*\(\s*'([^']+)'");
    for (final match in creationRegex2.allMatches(line)) {
      final type = match.group(1)!;
      final name = match.group(2)!;
      channels.add(DVFlutterPlatformChannel(
        name: name,
        type: type,
        file: filePath,
        line: lineNumber,
        suggestedFfiBinding: _suggestFfiBindingForChannel(type, name),
      ));
    }

    // Match channel.invokeMethod('method') - double quotes
    final invokeRegex = RegExp(
        r'(\w+)\.invokeMethod\s*\(\s*"([^"]+)"');
    for (final match in invokeRegex.allMatches(line)) {
      final channelVar = match.group(1)!;
      final method = match.group(2)!;
      channels.add(DVFlutterPlatformChannel(
        name: channelVar,
        type: 'MethodChannel',
        file: filePath,
        line: lineNumber,
        suggestedFfiBinding: _suggestFfiBinding(channelVar, method),
        methods: [method],
      ));
    }
    // Single quotes
    final invokeRegex2 = RegExp(
        r"(\w+)\.invokeMethod\s*\(\s*'([^']+)'");
    for (final match in invokeRegex2.allMatches(line)) {
      final channelVar = match.group(1)!;
      final method = match.group(2)!;
      channels.add(DVFlutterPlatformChannel(
        name: channelVar,
        type: 'MethodChannel',
        file: filePath,
        line: lineNumber,
        suggestedFfiBinding: _suggestFfiBinding(channelVar, method),
        methods: [method],
      ));
    }
  }

  void _extractStateManagement(
      String line, int lineNumber, String filePath, List<DVFlutterStateProvider> providers) {
    // Provider/ChangeNotifierProvider/StateProvider/Provider.value/etc. - DECLARATIONS only
    // Match: ChangeNotifierProvider(...), StateProvider(...), Provider.value(...), etc.
    // But NOT: ref.watch(provider), context.read(provider), etc.
    // Also match MultiProvider list items: ChangeNotifierProvider(create: (_) => Model())
    final providerRegex = RegExp(
        r'(ChangeNotifierProvider|StateProvider|FutureProvider|StreamProvider|Provider)\.(value|builder)?\s*\(|'
        r'(?:final|var|const)\s+(\w+)\s*=\s*(ChangeNotifierProvider|StateProvider|FutureProvider|StreamProvider|Provider)\.|'
        r'(?:final|var|const)\s+(\w+)\s*=\s*StateNotifierProvider\s*<|'
        r'(?:final|var|const)\s+(\w+)\s*=\s*ChangeNotifierProvider\s*<|'
        r'BlocProvider\s*<|CubitProvider\s*<|'
        r'ChangeNotifierProvider\s*\(|'
        r'StateProvider\s*\(|'
        r'FutureProvider\s*\(|'
        r'StreamProvider\s*\(|'
        r'ValueNotifier\s*<.*>\s*\(');
    if (providerRegex.hasMatch(line)) {
      String providerType = 'provider';
      String name = 'unknown';

      if (line.contains('BlocProvider') || line.contains('CubitProvider') ||
          line.contains('Bloc') && !line.contains('BlocBuilder') && !line.contains('BlocListener')) {
        providerType = 'bloc';
      } else if (line.contains('StateNotifierProvider') || line.contains('StateProvider')) {
        providerType = 'riverpod';
      } else if (line.contains('ChangeNotifierProvider') || line.contains('ChangeNotifier')) {
        providerType = 'change_notifier';
      } else if (line.contains('ValueNotifier')) {
        providerType = 'value_notifier';
      }

      // Extract name from declaration - for ChangeNotifierProvider(create: ...) we need to extract model name
      if (line.contains('ChangeNotifierProvider') && line.contains('create:')) {
        final modelMatch = RegExp(r'create:\s*\(_\s*\)\s*=>\s*(\w+)').firstMatch(line);
        if (modelMatch != null) {
          name = modelMatch.group(1)!;
        }
      } else {
        final varMatch = RegExp(r'(?:final|var|const)\s+(\w+)\s*=').firstMatch(line);
        if (varMatch != null) {
          name = varMatch.group(1)!;
        }
      }

      providers.add(DVFlutterStateProvider(
        type: providerType,
        name: name,
        file: filePath,
        line: lineNumber,
        suggestedSignalType: _suggestSignalType(providerType),
      ));
    }

    // Riverpod-specific: match ref.watch/read/listen only as USAGE, not declaration
    // We track these separately as they indicate Riverpod usage but aren't declarations
    final riverpodUsageRegex = RegExp(r'ref\.(watch|read|listen)\s*\(');
    if (riverpodUsageRegex.hasMatch(line)) {
      // This indicates Riverpod is used - we can note it but don't create a provider for each usage
      // The actual providers would be declared elsewhere
    }

    // Also check for ValueNotifier declarations (standalone)
    final valueNotifierRegex = RegExp(
        r'(?:final|var|const)\s+(\w+)\s*=\s*ValueNotifier\s*\(|'
        r'ValueNotifier\s*<[^>]+>\s+(\w+)\s*=');
    for (final match in valueNotifierRegex.allMatches(line)) {
      final name = match.group(1) ?? match.group(2) ?? 'unknown';
      providers.add(DVFlutterStateProvider(
        type: 'value_notifier',
        name: name,
        file: filePath,
        line: lineNumber,
        suggestedSignalType: _suggestSignalType('value_notifier'),
      ));
    }
  }

  // Helper methods
  String _routeNameFromPath(String path) {
    return path
        .replaceAll(RegExp(r'^\/+'), '')
        .replaceAll(RegExp(r'[:\{\}]'), '')
        .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_')
        .toLowerCase();
  }

  List<String> _extractPathParameters(String path) {
    final matches = RegExp(r'\{([^}]+)\}').allMatches(path);
    return matches.map((m) => m.group(1)!).toList();
  }

  String _suggestBackendFunctionName(String method, String url) {
    final path = Uri.parse(url).pathSegments.where((s) => s.isNotEmpty).join('_');
    return '${method.toLowerCase()}_$path'.replaceAll(RegExp(r'[^a-z0-9_]'), '');
  }

  String _suggestFfiBinding(String target, String method) {
    return 'native_${target.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}_${method.toLowerCase()}';
  }

  String _suggestFfiBindingForChannel(String type, String channel) {
    return 'native_${type.toLowerCase().replaceAll('channel', '')}_${channel.replaceAll(RegExp(r'[^a-z0-9]+'), '_')}';
  }

  String _suggestSignalType(String providerType) {
    switch (providerType) {
      case 'riverpod':
        return 'context.signal / DV.global';
      case 'bloc':
        return 'context.signal (Stream-based)';
      case 'change_notifier':
        return 'context.signal (Listenable-based)';
      case 'value_notifier':
        return 'context.signal (ValueListenable-based)';
      default:
        return 'context.signal';
    }
  }
}