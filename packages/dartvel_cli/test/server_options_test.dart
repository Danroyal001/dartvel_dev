// CORS and compression are two of the specification's built-in middlewares,
// and declaring either as a route middleware fails the build. That refusal
// is right -- both are decided once, when the server starts, so a per-route
// declaration cannot change anything -- but the reason it gave was
// unreachable advice: "pass cors: to the serve call". Nobody using Dartvel
// writes a serve call. The generated startBackend does, and it read no
// configuration at all, so a Dartvel application could not set a CORS policy
// and could not turn compression off.
//
// dartvel.server is where a server-wide decision belongs, next to the host
// and port that were already there.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dartvel_cli/src/build/server_options.dart';
import 'package:dartvel_core/dartvel.dart' show dvDefaultMaxBodyBytes;
import 'package:dartvel_cli/src/generators/backend_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Object? _dv(Map<String, Object?> server) =>
    YamlMap.wrap(<String, Object?>{'server': server});

void main() {
  group('what dartvel.server says about CORS', () {
    test('a project that says nothing gets no CORS headers', () {
      // Not "allow everything". A server that answers every origin is the
      // one setting most likely to be wrong, and defaulting to it would put
      // it on every application that never thought about the question.
      final DVServerOptions options =
          DVServerOptions.parse(YamlMap.wrap(<String, Object?>{}));

      expect(options.cors, isNull);
      expect(options.corsSource, isNull);
    });

    test('the origins a project names reach the emitted options', () {
      final DVServerOptions options = DVServerOptions.parse(
        _dv(<String, Object?>{
          'cors': <String, Object?>{
            'origins': <String>['https://app.example.com'],
            'methods': <String>['GET', 'POST'],
            'allowCredentials': true,
            'maxAge': 600,
          },
        }),
      );

      expect(options.cors?.origins, <String>['https://app.example.com']);
      expect(options.cors?.methods, <String>['GET', 'POST']);
      expect(options.cors?.allowCredentials, isTrue);
      expect(options.cors?.maxAgeSeconds, 600);
      expect(
        options.corsSource,
        allOf(
          contains("origins: <String>['https://app.example.com']"),
          contains('allowCredentials: true'),
          contains('maxAge: Duration(seconds: 600)'),
        ),
      );
    });

    test('origins: any is the wildcard, written as one word', () {
      final DVServerOptions options = DVServerOptions.parse(
        _dv(<String, Object?>{
          'cors': <String, Object?>{'origins': 'any'},
        }),
      );

      expect(options.cors?.allowAnyOrigin, isTrue);
      expect(options.corsSource, contains('allowAnyOrigin: true'));
    });

    test('credentials from any origin is refused at build time', () {
      // The browser refuses this combination itself: Access-Control-Allow-
      // Origin: * with credentials is not a policy, it is a request that is
      // never sent. Refused here, naming the two keys, rather than emitted
      // as an assertion that fires somewhere in a generated file.
      expect(
        () => DVServerOptions.parse(
          _dv(<String, Object?>{
            'cors': <String, Object?>{
              'origins': 'any',
              'allowCredentials': true,
            },
          }),
        ),
        throwsA(
          isA<FormatException>().having(
            (FormatException e) => e.message,
            'message',
            allOf(contains('allowCredentials'), contains('origins')),
          ),
        ),
      );
    });

    test('an origin that is not an origin is refused', () {
      // A path or a trailing slash never matches: the browser compares the
      // Origin header, which is scheme, host and port and nothing else. A
      // policy that silently matches nothing reads as CORS being broken.
      expect(
        () => DVServerOptions.parse(
          _dv(<String, Object?>{
            'cors': <String, Object?>{
              'origins': <String>['https://app.example.com/'],
            },
          }),
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('what dartvel.server says about compression', () {
    test('it is on unless the project turns it off', () {
      expect(
        DVServerOptions.parse(YamlMap.wrap(<String, Object?>{})).compression,
        isTrue,
      );
    });

    test('false is honoured', () {
      // A server behind a proxy that compresses already, or one serving
      // bytes that are compressed to begin with.
      expect(
        DVServerOptions.parse(_dv(<String, Object?>{'compression': false}))
            .compression,
        isFalse,
      );
    });

    test('a value that is not a boolean is refused rather than ignored', () {
      // compression: "false" is a string and a string is not false. Ignoring
      // it leaves compression on for somebody who wrote down that they
      // wanted it off.
      expect(
        () => DVServerOptions.parse(_dv(<String, Object?>{
          'compression': 'false',
        })),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('what dartvel.server says about trusted proxies', () {
    // Every per-source limit counts the client address, and a header naming
    // a client is believed only from a proxy listed here. The silent failures
    // are a list that did not reach the server -- every client behind the
    // proxy counted as the proxy -- and a range the build accepted but the
    // runtime could not read, or read as something wider.
    test('a project that says nothing trusts no proxy', () {
      final DVServerOptions options =
          DVServerOptions.parse(YamlMap.wrap(<String, Object?>{}));
      expect(options.trustedProxies, isEmpty);
      expect(options.forwardedHeader, isNull);
    });

    test('the ranges and the header a project names are read', () {
      final DVServerOptions options = DVServerOptions.parse(
        _dv(<String, Object?>{
          'trustedProxies': <String>['127.0.0.1/32', '::1', '10.0.0.0/8'],
          'forwardedHeader': 'forwarded',
        }),
      );
      expect(options.trustedProxies, <String>['127.0.0.1/32', '::1', '10.0.0.0/8']);
      expect(options.forwardedHeader, 'forwarded');
    });

    test('a range that is not one is refused, naming it', () {
      for (final Object bad in <Object>[
        <String>['10.0.0.0/33'],
        <String>['10.0.0.1/8'],
        <String>['caddy'],
        <Object>[8],
        '10.0.0.0/8',
        true,
      ]) {
        expect(
          () => DVServerOptions.parse(
              _dv(<String, Object?>{'trustedProxies': bad})),
          throwsA(isA<FormatException>().having((FormatException e) => e.message,
              'message', contains('dartvel.server.trustedProxies'))),
          reason: '$bad',
        );
      }
    });

    test('the IPv6 source prefix defaults to the runtime default', () {
      final DVServerOptions options =
          DVServerOptions.parse(YamlMap.wrap(<String, Object?>{}));
      expect(options.ipv6SourcePrefix, 64);
    });

    test('an IPv6 source prefix a project names is read', () {
      expect(
        DVServerOptions.parse(_dv(<String, Object?>{'ipv6SourcePrefix': 56}))
            .ipv6SourcePrefix,
        56,
      );
    });

    test('an IPv6 source prefix the runtime would refuse stops the build', () {
      // Refused here rather than at startup: a prefix of 0 would count every
      // IPv6 client on the internet as one source.
      for (final Object bad in <Object>[0, 31, 129, 64.5, '64', true]) {
        expect(
          () => DVServerOptions.parse(
              _dv(<String, Object?>{'ipv6SourcePrefix': bad})),
          throwsA(isA<FormatException>().having((FormatException e) => e.message,
              'message', contains('dartvel.server.ipv6SourcePrefix'))),
          reason: '$bad',
        );
      }
    });

    test('a header no proxy writes is refused', () {
      expect(
        () => DVServerOptions.parse(_dv(<String, Object?>{
          'trustedProxies': <String>['127.0.0.1'],
          'forwardedHeader': 'x-real-ip',
        })),
        throwsA(isA<FormatException>().having((FormatException e) => e.message,
            'message', contains('dartvel.server.forwardedHeader'))),
      );
    });
  });

  group('what the generated backend actually serves with', () {
    Future<String> routesFor(String pubspec,
        {Map<String, String> files = const <String, String>{}}) async {
      final Directory root = await Directory.systemTemp.createTemp(
        'dartvel_server_options_',
      );
      addTearDown(() => root.deleteSync(recursive: true));
      files.forEach((String path, String content) {
        File(p.join(root.path, path))
          ..createSync(recursive: true)
          ..writeAsStringSync(content);
      });
      Directory(p.join(root.path, '.dart_tool')).createSync();
      Directory(
        p.join(root.path, 'lib', 'dartvel_client'),
      ).createSync(recursive: true);
      Directory(
        p.join(root.path, 'lib', 'backend', 'functions'),
      ).createSync(recursive: true);
      File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync(pubspec);
      File(p.join(root.path, 'lib', 'backend', 'functions', 'ping.get.dart'))
          .writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';

@DVBackendFunction()
Future<String> handler() async => 'pong';
''');

      await BackendGenerator.generate(
        root: root.path,
        backendDir: 'lib/backend',
        pkgName: 'server_options_app',
        buildId: 'test-build',
        backendHost: '127.0.0.1',
        backendPort: 3000,
        apiBasePath: '/api',
      );

      // .dart_tool, which is where BackendGenerator writes it -- the
      // generated server is not application source.
      return File(
        p.join(root.path, '.dart_tool', 'dartvel_backend_routes.g.dart'),
      ).readAsStringSync();
    }

    test('a configured policy reaches the serve call', () async {
      // The whole point: the constant is emitted *and* passed. An earlier
      // feature emitted a correct value into a generated file that the
      // serve call never read, and the unit test for the value passed.
      final String routes = await routesFor('''
name: server_options_app
dartvel:
  server:
    cors:
      origins: [https://app.example.com]
      allowCredentials: true
    compression: false
''');

      expect(
        routes,
        contains(
          "const dv.CorsOptions? dartvelConfiguredCors = "
          "dv.CorsOptions(origins: <String>['https://app.example.com'], "
          // A credentialed policy answers the headers the generated client
          // sends (cors_credentials_test).
          "headers: <String>['content-type', 'x-dartvel-csrf-token'], "
          'allowCredentials: true);',
        ),
      );
      expect(routes, contains('const bool dartvelCompression = false;'));
      expect(routes, contains('cors: cors ?? dartvelConfiguredCors'));
      expect(
        routes,
        contains('compression: compression ?? dartvelCompression'),
      );
    });

    test('the largest request body reaches the serve call, with every '
        "route's own", () async {
      // The native server reads a body before any Dart runs, so this is the
      // only place the limit can be enforced. A value emitted and not passed
      // is a server reading any size while the pubspec says otherwise, and
      // a serve call without the router's limits caps every upload route at
      // this number.
      final String routes = await routesFor('''
name: server_options_app
dartvel:
  server:
    maxBodyBytes: 65536
''');

      expect(routes, contains('const int dartvelMaxBodyBytes = 65536;'));
      expect(routes, contains('maxBodyBytes: maxBodyBytes ?? dartvelMaxBodyBytes'));
      expect(routes, contains('routeBodyLimits: <dv.DVRouteBodyLimit>['));
      expect(routes, contains('    ...router.bodyLimits,\n  ]);'));
    });

    test('a project that sets no body limit gets the runtime default', () {
      expect(
        DVServerOptions.parse(YamlMap.wrap(<String, Object?>{})).maxBodyBytes,
        dvDefaultMaxBodyBytes,
      );
      expect(
        DVServerOptions.parse(_dv(<String, Object?>{'maxBodyBytes': 4096}))
            .maxBodyBytes,
        4096,
      );
    });

    test('a body limit that is not a positive whole number of bytes stops the '
        'build', () {
      // "16MB" is text, 0 reads no body at all, and 1.5 is not a byte count.
      // Each carried on as the default would be a limit somebody wrote down
      // and did not get.
      for (final Object value in <Object>['16MB', '65536', 0, -1, 1.5, true]) {
        expect(
          () => DVServerOptions.parse(_dv(<String, Object?>{'maxBodyBytes': value})),
          throwsA(isA<FormatException>().having((FormatException e) => e.message,
              'message', contains('dartvel.server.maxBodyBytes'))),
          reason: '$value',
        );
      }
    });

    test('a project that sets no request timeout gets the runtime default, and a number of seconds is read', () {
      expect(
        DVServerOptions.parse(YamlMap.wrap(<String, Object?>{})).requestTimeoutSeconds,
        isNull,
      );
      expect(
        DVServerOptions.parse(_dv(<String, Object?>{'requestTimeoutSeconds': 600}))
            .requestTimeoutSeconds,
        600,
      );
    });

    test('a request timeout that is not a positive whole number of seconds stops the build', () {
      // "10m" is text, 0 would time every request out at once, and 1.5 is not
      // a count of seconds: each carried on as the default would be a limit
      // somebody wrote down and did not get.
      for (final Object value in <Object>['10m', '600', 0, -1, 1.5, true]) {
        expect(
          () => DVServerOptions.parse(_dv(<String, Object?>{'requestTimeoutSeconds': value})),
          throwsA(isA<FormatException>().having((FormatException e) => e.message,
              'message', contains('dartvel.server.requestTimeoutSeconds'))),
          reason: '$value',
        );
      }
    });

    test('the request timeout reaches the serve call', () async {
      // A build upload from a slow uplink takes longer than the runtime's
      // 60 seconds (6 Dec 2026: a 40 MB file from a Mac answered 408). Emitted
      // and passed, or a setting that reads nothing.
      final String routes = await routesFor('''
name: server_options_app
dartvel:
  server:
    requestTimeoutSeconds: 600
''');

      expect(routes, contains('const int? dartvelRequestTimeoutSeconds = 600;'));
      expect(routes, contains('requestTimeout: dartvelRequestTimeoutSeconds == null ? const Duration(seconds: 60)'));
    });

    test('a project that sets none leaves the runtime default in the serve call', () async {
      final String routes = await routesFor('''
name: server_options_app
dartvel:
  server:
    compression: true
''');

      expect(routes, contains('const int? dartvelRequestTimeoutSeconds = null;'));
    });

    test('the trusted proxies reach the resolver the server installs',
        () async {
      // Emitted and installed, before serve: a list emitted into a constant
      // nothing reads leaves every client behind the proxy counted as it.
      final String routes = await routesFor('''
name: server_options_app
dartvel:
  server:
    trustedProxies: [127.0.0.1/32, "::1/128"]
    forwardedHeader: forwarded
''');

      expect(
        routes,
        contains("const List<String> dartvelTrustedProxies = "
            "<String>['127.0.0.1/32', '::1/128'];"),
      );
      expect(routes,
          contains("const String? dartvelForwardedHeader = 'forwarded';"));
      final int install = routes.indexOf(
          'core.DVClientAddress.install(core.DVClientAddress.fromConfiguration('
          'trustedProxies: dartvelTrustedProxies, '
          'forwardedHeader: dartvelForwardedHeader, '
          'ipv6SourcePrefix: dartvelIpv6SourcePrefix, '
          'environment: Platform.environment));');
      expect(install, isNot(-1));
    });

    test(
        'a running server counts a request through a trusted proxy as the '
        'client the proxy names, from the moment it serves', () async {
      // Run, not read: where the install sits in the generated text says
      // nothing once startBackend waits on anything before serving.
      final Map<String, Object?> trusted = await _serve(
        'dartvel:\n'
        '  backendHost: 127.0.0.1\n'
        '  server:\n'
        '    trustedProxies: [127.0.0.1/32]\n'
        '    forwardedHeader: forwarded\n',
      );
      expect(trusted['error'], isNull);
      expect(trusted['viaProxy'], '203.0.113.9');
      expect(trusted['direct'], '198.51.100.7',
          reason: 'a peer that is not the proxy is not believed');

      // The control: where no proxy is named, the proxy is the client.
      final Map<String, Object?> none =
          await _serve('dartvel:\n  backendHost: 127.0.0.1\n');
      expect(none['error'], isNull);
      expect(none['viaProxy'], '127.0.0.1');
    }, timeout: const Timeout(Duration(minutes: 8)));

    test('the IPv6 source prefix reaches the resolver the server installs',
        () async {
      final String routes = await routesFor('''
name: server_options_app
dartvel:
  server:
    ipv6SourcePrefix: 48
''');
      expect(routes, contains('const int dartvelIpv6SourcePrefix = 48;'));
      expect(routes, contains('ipv6SourcePrefix: dartvelIpv6SourcePrefix'));
      expect(
        await routesFor('name: server_options_app\n'),
        contains('const int dartvelIpv6SourcePrefix = 64;'),
      );
    });

    test('an IPv6 source prefix the runtime cannot use stops the build',
        () async {
      await expectLater(
        routesFor('''
name: server_options_app
dartvel:
  server:
    ipv6SourcePrefix: 8
'''),
        throwsA(isA<FormatException>()),
      );
    });

    test('a project that names no proxy trusts none', () async {
      final String routes = await routesFor('name: server_options_app\n');
      expect(routes,
          contains('const List<String> dartvelTrustedProxies = <String>[];'));
      expect(routes, contains('const String? dartvelForwardedHeader = null;'));
      expect(routes, contains('core.DVClientAddress.install('));
    });

    test('a trusted proxy range the runtime cannot read stops the build',
        () async {
      await expectLater(
        routesFor('''
name: server_options_app
dartvel:
  server:
    trustedProxies: [10.0.0.0/33]
'''),
        throwsA(isA<FormatException>()),
      );
    });

    test('dartvel.web.crossOriginIsolated sends COOP and COEP on every response',
        () async {
      // skwasm renders on a worker only on a cross-origin isolated page.
      // credentialless rather than require-corp: a cross-origin image or
      // font without a CORP header still loads, without cookies, instead of
      // being blocked.
      final String routes = await routesFor('''
name: server_options_app
dartvel:
  web:
    crossOriginIsolated: true
''');
      expect(routes, contains("'cross-origin-opener-policy': 'same-origin'"));
      expect(routes,
          contains("'cross-origin-embedder-policy': 'credentialless'"));
      expect(routes, contains('...core.dvDefaultSecurityHeaders'));
      expect(routes, contains('securityHeaders: dartvelSecurityHeaders'));
    });

    test('dartvel.security.pageCsp reaches serve() as the pages\' own policy',
        () async {
      // Queue 6d9: the server works out the inline script hashes itself, so
      // the policy is written once with 'inline-scripts' and never pinned to
      // one build's scripts in a proxy.
      final String routes = await routesFor('''
name: server_options_app
dartvel:
  security:
    pageCsp: "default-src 'self'; script-src 'self' 'inline-scripts' 'wasm-unsafe-eval'"
''');
      expect(
          routes,
          contains(
              "const String? dartvelPageContentSecurityPolicy = 'default-src \\'self\\'; script-src \\'self\\' \\'inline-scripts\\' \\'wasm-unsafe-eval\\'';"));
      expect(routes,
          contains('pageContentSecurityPolicy: dartvelPageContentSecurityPolicy'));
    });

    test('without pageCsp no page policy is sent', () async {
      final String routes = await routesFor('name: server_options_app\n');
      expect(routes,
          contains('const String? dartvelPageContentSecurityPolicy = null;'));
    });

    test('a wasm app that embeds nothing from another site gets them by default',
        () async {
      // WebAssembly is the default web build, and skwasm draws on a worker
      // only on a cross-origin isolated page.
      final String routes = await routesFor('name: server_options_app\n');
      expect(routes, contains("'cross-origin-opener-policy': 'same-origin'"));
      expect(routes,
          contains("'cross-origin-embedder-policy': 'credentialless'"));
    });

    test('but not when the app turns them off, or turns wasm off', () async {
      for (final String web in <String>[
        '    crossOriginIsolated: false\n',
        '    wasm: false\n',
      ]) {
        final String routes = await routesFor(
            'name: server_options_app\ndartvel:\n  web:\n$web');
        expect(routes, isNot(contains('cross-origin-opener-policy')),
            reason: web);
        expect(routes, contains('securityHeaders: dartvelSecurityHeaders'));
      }
    });

    test('nor when the app embeds or runs something from another site',
        () async {
      // A third-party script (a payment or sign-in SDK) usually opens a
      // popup or an iframe; COOP same-origin cuts the popup off from the
      // page, and COEP blocks an iframe that does not opt in. An iframe or
      // a platform view in the app's own code, or a package known to embed
      // one, is the same. None of these is guessed safe.
      final Map<String, Map<String, String>> blockers =
          <String, Map<String, String>>{
        'a script from another site': <String, String>{
          'web/index.html': '<html><head><script src="https://js.paystack.co/v1/inline.js"></script></head></html>',
        },
        'an iframe in the page': <String, String>{
          'web/index.html': '<html><body><iframe src="https://maps.example.com"></iframe></body></html>',
        },
        'a platform view in the app': <String, String>{
          'lib/pages/map.dart': "Widget build() => HtmlElementView(viewType: 'map');",
        },
      };
      for (final MapEntry<String, Map<String, String>> blocker
          in blockers.entries) {
        final String routes =
            await routesFor('name: server_options_app\n', files: blocker.value);
        expect(routes, isNot(contains('cross-origin-opener-policy')),
            reason: blocker.key);
      }
      final String routes = await routesFor('''
name: server_options_app
dependencies:
  google_sign_in_web: ^1.0.0
''');
      expect(routes, isNot(contains('cross-origin-opener-policy')),
          reason: 'a package that opens a sign-in popup');
    });

    test('the app can still insist, whatever it embeds', () async {
      final String routes = await routesFor('''
name: server_options_app
dartvel:
  web:
    crossOriginIsolated: true
''', files: <String, String>{
        'web/index.html': '<script src="https://js.paystack.co/v1/inline.js"></script>',
      });
      expect(routes, contains("'cross-origin-opener-policy': 'same-origin'"));
    });

    test('the build says why a wasm app is not isolated', () {
      final Directory root =
          Directory.systemTemp.createTempSync('dartvel_coi_reasons_');
      addTearDown(() => root.deleteSync(recursive: true));
      File(p.join(root.path, 'pubspec.yaml'))
          .writeAsStringSync('name: app\n');
      File(p.join(root.path, 'web', 'index.html'))
        ..createSync(recursive: true)
        ..writeAsStringSync('<script src="https://js.paystack.co/v1/inline.js"></script>');
      final List<String> reasons = dvCrossOriginIsolationBlockers(root.path);
      expect(reasons.single, contains('https://js.paystack.co'));
      expect(reasons.single, contains('web/index.html'));
    });

    test('crossOriginIsolated takes true or false, nothing else', () {
      expect(
        () => DVServerOptions.parse(YamlMap.wrap(<String, Object?>{
          'web': <String, Object?>{'crossOriginIsolated': 'yes'},
        })),
        throwsFormatException,
      );
    });

    test('a project that configured nothing sends no CORS headers', () async {
      final String routes = await routesFor('name: server_options_app\n');

      expect(
        routes,
        contains('const dv.CorsOptions? dartvelConfiguredCors = null;'),
      );
      expect(routes, contains('const bool dartvelCompression = true;'));
    });

    test('a configuration the build cannot honour stops the build', () async {
      // Rather than generating a server that ignores it. Somebody wrote
      // this down deliberately, and the quiet failure is a CORS policy that
      // is not applied on an application that looks built.
      await expectLater(
        routesFor('''
name: server_options_app
dartvel:
  server:
    cors:
      origins: any
      allowCredentials: true
'''),
        throwsA(isA<FormatException>()),
      );
    });
  });
}

const String _serveProbe = r'''
import 'dart:convert';
import 'dart:io';

import 'package:dartvel_core/dartvel.dart' hide Platform;

import '../.dart_tool/dartvel_backend_routes.g.dart' as gen;

Future<void> main() async {
  final Map<String, Object?> out = <String, Object?>{};
  try {
    final dynamic handle = await gen.startBackend(host: '127.0.0.1', port: 0);
    // Read as the server's first request would be, the moment it serves.
    out['viaProxy'] = DVClientAddress.sourceOf(<String, Object?>{
      'peerAddress': '127.0.0.1',
      'headers': <String, Object?>{'forwarded': 'for=203.0.113.9'},
    });
    out['direct'] = DVClientAddress.sourceOf(<String, Object?>{
      'peerAddress': '198.51.100.7',
      'headers': <String, Object?>{'forwarded': 'for=203.0.113.9'},
    });
    await handle.stop();
  } on Object catch (error) {
    out['error'] = '$error';
  }
  stdout.writeln('PROBE ${jsonEncode(out)}');
  exit(0);
}
''';

/// Generates a backend project whose pubspec ends with [dartvel], starts its
/// server as the generated entry point does, and reports what it resolved.
Future<Map<String, Object?>> _serve(String dartvel) async {
  final Uri cli = (await Isolate.resolvePackageUri(
    Uri.parse('package:dartvel_cli/src/generators/routes_generator.dart'),
  ))!;
  final String packages = p.dirname(
    p.dirname(p.dirname(p.dirname(p.dirname(cli.toFilePath())))),
  );
  final Directory project =
      Directory.systemTemp.createTempSync('dv_server_options_run_');
  try {
    void write(String relative, String content) {
      File(p.join(project.path, relative))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(content);
    }

    final String core = p.join(packages, 'dartvel_core');
    final String shelf = p.join(packages, 'dartvel_shelf');
    final String dependencies = '  dartvel_core:\n    path: $core\n'
        '  dartvel_shelf:\n    path: $shelf\n';
    write(
      'pubspec.yaml',
      'name: server_options_probe\npublish_to: none\n'
          'environment:\n  sdk: ^3.13.0\n'
          'dependencies:\n$dependencies$dartvel',
    );
    write('pubspec_overrides.yaml', 'dependency_overrides:\n$dependencies');
    write(
      'lib/backend/functions/ping.get.dart',
      "import 'package:dartvel_core/dartvel.dart';\n\n"
          '@DVBackendFunction()\n'
          "Future<String> _ping() async => 'pong';\n",
    );
    write('bin/probe.dart', _serveProbe);
    final String cliPackage = p.join(packages, 'dartvel_cli');
    final ProcessResult generated = await Process.run(
      Platform.resolvedExecutable,
      <String>[
        '--packages=${p.join(cliPackage, '.dart_tool', 'package_config.json')}',
        p.join(cliPackage, 'bin', 'routes.dart'),
      ],
      workingDirectory: project.path,
    );
    if (generated.exitCode != 0) {
      fail('dartvel routes failed:\n${generated.stdout}\n${generated.stderr}');
    }
    final ProcessResult resolved = await Process.run(
        Platform.resolvedExecutable, <String>['pub', 'get'],
        workingDirectory: project.path);
    if (resolved.exitCode != 0) {
      fail('dart pub get failed:\n${resolved.stderr}');
    }
    final ProcessResult result = await Process.run(
      Platform.resolvedExecutable,
      <String>['run', 'bin/probe.dart'],
      workingDirectory: project.path,
    ).timeout(const Duration(minutes: 3));
    final String? line = const LineSplitter()
        .convert('${result.stdout}')
        .where((String l) => l.startsWith('PROBE '))
        .firstOrNull;
    if (result.exitCode != 0 || line == null) {
      fail('the probe did not run (exit ${result.exitCode}):\n'
          '${result.stdout}\n${result.stderr}');
    }
    return jsonDecode(line.substring('PROBE '.length)) as Map<String, Object?>;
  } finally {
    project.deleteSync(recursive: true);
  }
}
