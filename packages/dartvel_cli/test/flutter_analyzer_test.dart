// Tests for DVFlutterProjectAnalyzer

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'package:dartvel_cli/src/analysis/flutter_analyzer.dart';

void main() {
  group('DVFlutterProjectAnalyzer', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('dv_analyzer_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    void write(String rel, String content) {
      final file = File(p.join(tempDir.path, rel));
      file.createSync(recursive: true);
      file.writeAsStringSync(content);
    }

    test('analyzes go_router routes', () async {
      write('pubspec.yaml', 'name: test_app\n');
      write('lib/main.dart', '''
import 'package:go_router/go_router.dart';

final router = GoRouter(
  routes: [
    GoRoute(path: '/', name: 'home', builder: (c, s) => Home()),
    GoRoute(path: '/counter', name: 'counter', builder: (c, s) => Counter()),
    GoRoute(path: '/settings', name: 'settings', builder: (c, s) => Settings()),
  ],
);
''');

      final analyzer = DVFlutterProjectAnalyzer(sourcePath: tempDir.path);
      final analysis = await analyzer.analyze();

      expect(analysis.errors, isEmpty);
      expect(analysis.routes.length, 3);
      expect(analysis.routes[0].path, '/');
      expect(analysis.routes[0].type, 'go_router');
      expect(analysis.routes[1].path, '/counter');
      expect(analysis.routes[2].path, '/settings');
    });

    test('analyzes MaterialApp routes', () async {
      write('pubspec.yaml', 'name: test_app\n');
      write('lib/main.dart', '''
import 'package:flutter/material.dart';

void main() {
  runApp(MaterialApp(
    routes: {
      '/': (context) => Home(),
      '/about': (context) => About(),
    },
  ));
}
''');

      final analyzer = DVFlutterProjectAnalyzer(sourcePath: tempDir.path);
      final analysis = await analyzer.analyze();

      expect(analysis.errors, isEmpty);
      expect(analysis.routes.length, 2);
      expect(analysis.routes[0].type, 'material');
      expect(analysis.routes[1].type, 'material');
    });

    test('analyzes Navigator.pushNamed calls', () async {
      write('pubspec.yaml', 'name: test_app\n');
      write('lib/main.dart', '''
import 'package:flutter/material.dart';

void navigate(BuildContext context) {
  Navigator.pushNamed(context, '/detail');
  Navigator.pushReplacementNamed(context, '/replace');
}
''');

      final analyzer = DVFlutterProjectAnalyzer(sourcePath: tempDir.path);
      final analysis = await analyzer.analyze();

      expect(analysis.errors, isEmpty);
      expect(analysis.routes.length, 2);
      expect(analysis.routes[0].type, 'navigator');
      expect(analysis.routes[1].type, 'navigator');
    });

    test('analyzes ChangeNotifierProvider declarations', () async {
      write('pubspec.yaml', 'name: test_app\ndependencies:\n  provider: ^6.0.0\n');
      write('lib/main.dart', '''
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

void main() {
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => CounterModel()),
      ChangeNotifierProvider(create: (_) => UserModel()),
    ],
    child: MyApp(),
  ));
}

class CounterModel extends ChangeNotifier {}
class UserModel extends ChangeNotifier {}
''');

      final analyzer = DVFlutterProjectAnalyzer(sourcePath: tempDir.path);
      final analysis = await analyzer.analyze();

      expect(analysis.errors, isEmpty);
      expect(analysis.stateProviders.length, 2);
      expect(analysis.stateProviders[0].type, 'change_notifier');
      expect(analysis.stateProviders[0].name, 'CounterModel');
      expect(analysis.stateProviders[1].name, 'UserModel');
    });

    test('analyzes Riverpod StateNotifierProvider', () async {
      write('pubspec.yaml', 'name: test_app\ndependencies:\n  flutter_riverpod: ^2.0.0\n');
      write('lib/providers.dart', '''
import 'package:flutter_riverpod/flutter_riverpod.dart';

final counterProvider = StateNotifierProvider<CounterNotifier, int>((ref) {
  return CounterNotifier();
});

final userProvider = StateNotifierProvider<UserNotifier, UserState>((ref) {
  return UserNotifier();
});
''');

      final analyzer = DVFlutterProjectAnalyzer(sourcePath: tempDir.path);
      final analysis = await analyzer.analyze();

      expect(analysis.errors, isEmpty);
      expect(analysis.stateProviders.length, 2);
      expect(analysis.stateProviders[0].type, 'riverpod');
      expect(analysis.stateProviders[0].name, 'counterProvider');
      expect(analysis.stateProviders[1].name, 'userProvider');
    });

    test('analyzes HTTP calls with Uri.parse', () async {
      write('pubspec.yaml', 'name: test_app\ndependencies:\n  http: ^1.0.0\n');
      write('lib/api.dart', '''
import 'package:http/http.dart' as http;

Future<void> fetchData() async {
  final response = await http.get(
    Uri.parse('https://api.example.com/posts/1'),
  );
  
  final response2 = await http.post(
    Uri.parse('https://api.example.com/posts'),
    body: '{}',
  );
}
''');

      final analyzer = DVFlutterProjectAnalyzer(sourcePath: tempDir.path);
      final analysis = await analyzer.analyze();

      expect(analysis.errors, isEmpty);
      expect(analysis.httpCalls.length, 2);
      expect(analysis.httpCalls[0].method, 'GET');
      expect(analysis.httpCalls[0].url, 'https://api.example.com/posts/1');
      expect(analysis.httpCalls[1].method, 'POST');
      expect(analysis.httpCalls[1].url, 'https://api.example.com/posts');
    });

    test('analyzes platform channels', () async {
      write('pubspec.yaml', 'name: test_app\n');
      write('lib/platform.dart', '''
import 'package:flutter/services.dart';

final MethodChannel channel = MethodChannel('com.example/methods');
final EventChannel eventChannel = EventChannel('com.example/events');

void callMethod() {
  channel.invokeMethod('getData');
}
''');

      final analyzer = DVFlutterProjectAnalyzer(sourcePath: tempDir.path);
      final analysis = await analyzer.analyze();

      expect(analysis.errors, isEmpty);
      expect(analysis.platformChannels.length >= 2, isTrue);
      // Should detect at least the MethodChannel creation and invokeMethod
      final methodChannels = analysis.platformChannels.where((c) => c.type == 'MethodChannel').toList();
      expect(methodChannels.length, greaterThanOrEqualTo(1));
    });

    test('parses dependencies from pubspec.yaml', () async {
      write('pubspec.yaml', '''
name: test_app
dependencies:
  flutter:
    sdk: flutter
  provider: ^6.0.0
  go_router: ^14.0.0
  http: ^1.0.0
  dio: ^5.0.0
''');

      final analyzer = DVFlutterProjectAnalyzer(sourcePath: tempDir.path);
      final analysis = await analyzer.analyze();

      expect(analysis.dependencies, contains('provider'));
      expect(analysis.dependencies, contains('go_router'));
      expect(analysis.dependencies, contains('http'));
      expect(analysis.dependencies, contains('dio'));
    });

    test('parses assets from pubspec.yaml', () async {
      write('pubspec.yaml', '''
name: test_app
flutter:
  assets:
    - assets/images/logo.png
    - assets/data/config.json
''');

      final analyzer = DVFlutterProjectAnalyzer(sourcePath: tempDir.path);
      final analysis = await analyzer.analyze();

      expect(analysis.assets, contains('assets/images/logo.png'));
      expect(analysis.assets, contains('assets/data/config.json'));
    });
  });
}