// Application-defined middleware reaches the generated route.
//
// The key set was closed, and the class meant to extend it (MiddlewareManager)
// had no caller. These assert on the generated router rather than on the
// parser: a correct parser that nothing calls is a mistake this repository
// has already made twice.
import 'dart:io';

import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'generated_router.dart';

const String _pubspec = '''
name: middleware_app
dartvel:
  middleware:
    global: [requestLogging]
    groups:
      admin: [auth, "role:admin"]
      secure: ["@admin", securityHeaders]
      pageGuard: [auth, maintenance]
''';

const String _role = '''
import 'package:dartvel_core/dartvel.dart';

@DVMiddleware.define('role')
Future<void> _role(DVMiddlewareCall call) async {
  if (call.data['role'] != call.argument(0)) {
    call.refuse(403, 'That needs the role.');
  }
}
''';

Future<Directory> _project({String pubspec = _pubspec, bool withRole = true}) async {
  final Directory root = await Directory.systemTemp.createTemp('dartvel_app_middleware_');
  Directory(p.join(root.path, '.dart_tool')).createSync();
  Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'backend', 'functions')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'backend', 'middleware')).createSync(recursive: true);
  Directory(p.join(root.path, 'lib', 'pages')).createSync(recursive: true);
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(pubspec);
  if (withRole) {
    File(p.join(root.path, 'lib', 'backend', 'middleware', 'role.dart'))
        .writeAsStringSync(_role);
  }
  return root;
}

void _function(Directory root, String file, String middleware, {String name = 'order'}) {
  File(p.join(root.path, 'lib', 'backend', 'functions', file)).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction(middleware: $middleware)
Future<Map<String, bool>> _$name() async => <String, bool>{'ok': true};
''');
}

Future<void> _generate(Directory root) => BackendGenerator.generate(
      root: root.path,
      backendDir: 'lib/backend',
      pkgName: 'middleware_app',
      buildId: 'test-build',
      backendHost: '127.0.0.1',
      backendPort: 3000,
      apiBasePath: '/api',
    );

String _routes(Directory root) =>
    File(p.join(root.path, '.dart_tool', 'dartvel_backend_routes.g.dart')).readAsStringSync();

Matcher _refusing(String text) => throwsA(
      isA<StateError>().having((StateError e) => e.message, 'message', contains(text)),
    );

void main() {
  test('use() carries the name and its arguments into the route', () async {
    final Directory root = await _project(pubspec: 'name: middleware_app\n');
    try {
      _function(root, 'order.post.dart',
          "[DVMiddlewares.auth, DVMiddlewares.use('role', args: ['admin'])]");
      await _generate(root);
      expect(dvRouteSource(_routes(root), '/order'),
          contains("_dvGuarded(req, const <String>['auth', 'role:admin'],"));
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test('global middleware leads every route, groups expand in place and nested, duplicates collapse', () async {
    final Directory root = await _project();
    try {
      _function(root, 'order.post.dart',
          "[DVMiddlewares.group('secure'), DVMiddlewares.use('role', args: ['x']), DVMiddlewares.auth]");
      await _generate(root);
      expect(
        dvRouteSource(_routes(root), '/order'),
        contains("_dvGuarded(req, const <String>["
            "'requestLogging', 'auth', 'role:admin', 'securityHeaders', 'role:x'],"),
      );
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test('a route declaring nothing still gets the global list', () async {
    final Directory root = await _project();
    try {
      File(p.join(root.path, 'lib', 'backend', 'functions', 'ping.get.dart'))
          .writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<String> _ping() async => 'pong';
''');
      await _generate(root);
      expect(dvRouteSource(_routes(root), '/ping'),
          contains("_dvGuarded(req, const <String>['requestLogging'],"));
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test('without() removes a global key, a group member and a custom middleware whatever its arguments', () async {
    final Directory root = await _project();
    try {
      _function(
        root,
        'order.post.dart',
        '[DVMiddlewares.group(\'admin\'), DVMiddlewares.without(DVMiddlewares.requestLogging), '
        "DVMiddlewares.without(DVMiddlewares.use('role'))]",
      );
      await _generate(root);
      expect(dvRouteSource(_routes(root), '/order'),
          contains("_dvGuarded(req, const <String>['auth'],"));
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test('without() of a group removes every member', () async {
    final Directory root = await _project();
    try {
      _function(
        root,
        'order.post.dart',
        "[DVMiddlewares.group('secure'), DVMiddlewares.without(DVMiddlewares.group('admin'))]",
      );
      await _generate(root);
      expect(dvRouteSource(_routes(root), '/order'),
          contains("_dvGuarded(req, const <String>['requestLogging', 'securityHeaders'],"));
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test('definitions are lowered, registered once, and verified before serving', () async {
    final Directory root = await _project();
    try {
      _function(root, 'order.post.dart', "[DVMiddlewares.use('role', args: ['admin'])]");
      await _generate(root);
      final String routes = _routes(root);
      expect(routes, contains("import 'dartvel_backend_mw0.g.dart' as mw0;"));
      expect(routes, contains("core.DVMiddlewareRegistry.define('role', mw0.dvMiddlewareFn0);"));
      expect(routes, contains("core.DVMiddlewareRegistry.verifyDefined(const <String>['role']);"));
      // Once however many routers are built.
      expect(routes, contains('if (_dvMiddlewareRegistered) return;'));
      final String lowered =
          File(p.join(root.path, '.dart_tool', 'dartvel_backend_mw0.g.dart')).readAsStringSync();
      expect(lowered, contains('Future<void> dvMiddlewareFn0(DVMiddlewareCall call)'));
      expect(lowered, contains('call.refuse(403'));
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test('a route with no application middleware registers and verifies nothing', () async {
    final Directory root = await _project(pubspec: 'name: middleware_app\n', withRole: false);
    try {
      _function(root, 'order.post.dart', '[DVMiddlewares.auth]');
      await _generate(root);
      final String routes = _routes(root);
      expect(routes, isNot(contains('DVMiddlewareRegistry')));
      expect(routes, isNot(contains('_dvMiddlewareRegistered')));
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  test('the generated guard runs the response stage', () async {
    final Directory root = await _project();
    try {
      _function(root, 'order.post.dart', "[DVMiddlewares.use('role', args: ['admin'])]");
      await _generate(root);
      final String routes = _routes(root);
      expect(routes, contains('mw.afterHooks.isEmpty'));
      expect(routes, contains('_dvAfterMiddleware(mw, response)'));
      expect(routes, contains('await mw.runAfter('));
    } finally {
      root.deleteSync(recursive: true);
    }
  });

  group('the build refuses what it cannot run', () {
    test('a group nobody declared', () async {
      final Directory root = await _project();
      try {
        _function(root, 'order.post.dart', "[DVMiddlewares.group('nobody')]");
        await expectLater(_generate(root), _refusing('"nobody"'));
      } finally {
        root.deleteSync(recursive: true);
      }
    });

    test('a group that contains itself', () async {
      final Directory root = await _project(pubspec: '''
name: middleware_app
dartvel:
  middleware:
    groups:
      a: ["@b"]
      b: ["@a"]
''');
      try {
        _function(root, 'order.post.dart', '[DVMiddlewares.auth]');
        await expectLater(_generate(root), _refusing('contains itself'));
      } finally {
        root.deleteSync(recursive: true);
      }
    });

    test('a middleware nothing defines, naming it and where to define it', () async {
      final Directory root = await _project(withRole: false);
      try {
        _function(root, 'order.post.dart', "[DVMiddlewares.use('role', args: ['admin'])]");
        await expectLater(
          _generate(root),
          throwsA(isA<StateError>().having(
            (StateError e) => e.message,
            'message',
            allOf(contains('"role"'), contains('@DVMiddleware.define'), contains('lib/backend/middleware')),
          )),
        );
      } finally {
        root.deleteSync(recursive: true);
      }
    });

    test('a definition named like a built-in key', () async {
      final Directory root = await _project(withRole: false);
      try {
        File(p.join(root.path, 'lib', 'backend', 'middleware', 'auth.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVMiddleware.define('auth')
Future<void> _auth(DVMiddlewareCall call) async {}
''');
        _function(root, 'order.post.dart', '[DVMiddlewares.auth]');
        await expectLater(_generate(root), _refusing('built-in'));
      } finally {
        root.deleteSync(recursive: true);
      }
    });

    test('use() of a built-in key points at the constant', () async {
      final Directory root = await _project();
      try {
        _function(root, 'order.post.dart', "[DVMiddlewares.use('auth')]");
        await expectLater(_generate(root), _refusing('DVMiddlewares.auth'));
      } finally {
        root.deleteSync(recursive: true);
      }
    });

    test('an argument that is not a string literal', () async {
      final Directory root = await _project();
      try {
        _function(root, 'order.post.dart', "[DVMiddlewares.use('role', args: [roleName])]");
        await expectLater(_generate(root), _refusing('string literal'));
      } finally {
        root.deleteSync(recursive: true);
      }
    });

    test('a list entry that is not a DVMiddlewares expression', () async {
      final Directory root = await _project();
      try {
        _function(root, 'order.post.dart', '[someMiddleware]');
        await expectLater(_generate(root), _refusing('typed DVMiddlewares'));
      } finally {
        root.deleteSync(recursive: true);
      }
    });

    test('a middleware defined with a function that takes no call', () async {
      final Directory root = await _project(withRole: false);
      try {
        File(p.join(root.path, 'lib', 'backend', 'middleware', 'role.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVMiddleware.define('role')
Future<void> _role() async {}
''');
        _function(root, 'order.post.dart', "[DVMiddlewares.use('role', args: ['x'])]");
        await expectLater(_generate(root), _refusing('DVMiddlewareCall'));
      } finally {
        root.deleteSync(recursive: true);
      }
    });

    test('application middleware on a page, with where it can run instead', () async {
      final Directory root = await _project();
      try {
        File(p.join(root.path, 'lib', 'pages', 'admin.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVPage(middleware: [DVMiddlewares.use('role', args: ['admin'])])
void adminPage() {}
''');
        _function(root, 'order.post.dart', '[DVMiddlewares.auth]');
        await expectLater(
          _generate(root),
          throwsA(isA<StateError>().having(
            (StateError e) => e.message,
            'message',
            allOf(contains('page'), contains('role'), contains('@DVBackendFunction')),
          )),
        );
      } finally {
        root.deleteSync(recursive: true);
      }
    });
  });

  test('a page group of page-capable keys expands into the router', () async {
    final Directory root = await _project();
    try {
      File(p.join(root.path, 'lib', 'pages', 'checkout.dart')).writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';
import 'package:flutter/widgets.dart';

@DVPage(middleware: [DVMiddlewares.group('pageGuard'), DVMiddlewares.without(DVMiddlewares.maintenance)])
Widget checkoutPage(BuildContext context) => const SizedBox.shrink();
''');
      await ClientGenerator.generate(
        root: root.path,
        pagesDir: 'lib/pages',
        pkgName: 'middleware_app',
        buildId: 'test-build',
        backendHost: '127.0.0.1',
        backendPort: 3000,
        devBackendHost: 'http://localhost:3000',
        prodBackendHost: 'https://api.example.test',
        apiBasePath: '/api',
        envFiles: const <String>[],
        seoSiteName: 'App',
        seoTitle: 'App',
        seoDesc: 'App',
        seoImage: '',
        seoTwitter: '',
        defaultTransition: 'fade',
        durationMs: 200,
        curve: 'easeInOut',
        normalizeTrailing: true,
        notFoundRedirect: '',
        plugins: const <String>[],
        ota: false,
        dv: YamlMap.wrap(<String, Object?>{}),
      );
      final String router =
          File(p.join(root.path, 'lib', 'dartvel_client', 'router.g.dart')).readAsStringSync();
      final String checkout = dvPageRouteSource(router, '/checkout');
      expect(checkout, contains("'auth'"));
      expect(checkout, isNot(contains("'maintenance'")));
      expect(checkout, isNot(contains("'requestLogging'")),
          reason: 'the global list is for backend functions');
    } finally {
      root.deleteSync(recursive: true);
    }
  });
}
