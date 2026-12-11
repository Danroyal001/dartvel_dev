// dartvel.auth.passwordReset, read by the generators: the two pages, the mail,
// the link the sign-in form shows, and the switch that turns it all off.
//
// What the endpoints do is dartvel_core's password_reset_endpoints_test and the
// real generated server's password_reset_backend_test. This pins what only the
// generators decide:
//  * a reset page behind the sign-in gate, so somebody who forgot their
//    password (and so cannot sign in) is sent to sign in;
//  * either page listed in navigation for everybody;
//  * the sign-in form linking to a page that does not exist, or not linking to
//    the one that does;
//  * the link in the subject of the mail.
import 'dart:io';

import 'package:dartvel_cli/src/generators/account_generator.dart';
import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Map<Object?, Object?> _dv(String yaml) => loadYaml(yaml) as YamlMap;

Future<String> _router(String config) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_password_reset_');
  addTearDown(() => root.deleteSync(recursive: true));
  Directory(p.join(root.path, 'lib', 'dartvel_client')).createSync(recursive: true);
  File(p.join(root.path, 'lib', 'pages', 'index.dart'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('''
import 'package:dartvel_core/dartvel.dart';
import 'package:flutter/widgets.dart';

@DVPage()
Widget homePage(BuildContext context) => const SizedBox.shrink();
''');
  await ClientGenerator.generate(
    root: root.path,
    pagesDir: 'lib/pages',
    pkgName: 'bank_app',
    buildId: 'test-build',
    backendHost: '127.0.0.1',
    backendPort: 3000,
    devBackendHost: 'http://localhost:3000',
    prodBackendHost: 'https://api.example.test',
    apiBasePath: '/api',
    envFiles: const <String>[],
    seoSiteName: 'Bank',
    seoTitle: 'Bank',
    seoDesc: 'Bank',
    seoImage: '',
    seoTwitter: '',
    defaultTransition: 'fade',
    durationMs: 200,
    curve: 'easeInOut',
    normalizeTrailing: true,
    notFoundRedirect: '',
    plugins: const <String>[],
    ota: false,
    dv: loadYaml(config) as YamlMap,
  );
  return File(p.join(root.path, 'lib', 'dartvel_client', 'router.g.dart'))
      .readAsStringSync();
}

String _route(String router, String path) {
  final int at = router.indexOf("path: '$path'");
  expect(at, isNot(-1), reason: 'no route for $path');
  final int next = router.indexOf('GoRoute(', at);
  return router.substring(at, next == -1 ? router.length : next);
}

void main() {
  group('the switch', () {
    test('nothing declared is on', () {
      expect(AccountGenerator.readPasswordReset(const <Object?, Object?>{}), isTrue);
      expect(AccountGenerator.readPasswordReset(_dv('auth:\n  pages: false\n')), isTrue);
    });

    test('true and false are read as written', () {
      expect(AccountGenerator.readPasswordReset(_dv('auth:\n  passwordReset: true\n')), isTrue);
      expect(AccountGenerator.readPasswordReset(_dv('auth:\n  passwordReset: false\n')), isFalse);
    });

    for (final String bad in <String>['yes', 'off', '"true"', '1', 'required']) {
      test('"$bad" stops the build naming the key', () {
        expect(
          () => AccountGenerator.readPasswordReset(_dv('auth:\n  passwordReset: $bad\n')),
          throwsA(isA<StateError>().having(
              (StateError e) => e.message, 'message', contains('dartvel.auth.passwordReset'))),
        );
      });
    }

    test('an application with no accounts has none', () {
      expect(AccountGenerator.readPasswordReset(_dv('auth: false\n')), isFalse);
    });
  });

  group('the pages', () {
    test('are served at /forgot-password and /reset-password, open to somebody signed out', () async {
      final String router = await _router('{}');
      expect(_route(router, '/forgot-password'), contains('DV.Auth.ForgotPasswordPage()'));
      expect(_route(router, '/reset-password'), contains('DV.Auth.ResetPasswordPage(query: state.uri.query)'));
      expect(_route(router, '/forgot-password'), isNot(contains('requireSession')));
      expect(_route(router, '/reset-password'), isNot(contains('requireSession')));
    });

    test('are left out when reset is off', () async {
      final String router = await _router('auth:\n  passwordReset: false\n');
      expect(router, isNot(contains('/forgot-password')));
      expect(router, isNot(contains('/reset-password')));
      expect(router, isNot(contains('ForgotPasswordPage')));
    });

    test('can be placed at other paths, which the server then mails links to', () async {
      final String router =
          await _router('auth:\n  pages:\n    resetPassword: /new-password\n    forgotPassword: /lost\n');
      expect(_route(router, '/new-password'), contains('ResetPasswordPage(query: state.uri.query)'));
      expect(_route(router, '/lost'), contains('ForgotPasswordPage()'));
      expect(router, isNot(contains("path: '/reset-password'")));
    });

    test('are not navigation entries: they are where a person lands, not somewhere to go', () async {
      final String router = await _router('{}');
      final int at = router.indexOf('dartvelAccountPages');
      final String entries = router.substring(at, router.indexOf('];', at));
      expect(entries, isNot(contains('forgotPassword')));
      expect(entries, isNot(contains('resetPassword')));
    });

    test('are not behind the sign-in gate in the list of guarded routes', () async {
      final String router = await _router('{}');
      final int at = router.indexOf('dartvelGuardedRoutes');
      final String guarded = router.substring(at, router.indexOf(';', at));
      expect(guarded, isNot(contains('password')));
    });
  });

  group('the sign-in form\'s link', () {
    test('points at the generated page by default', () async {
      final String router = await _router('{}');
      expect(router, contains("forgotPassword: DVRouteTarget('/forgot-password')"));
    });

    test('points at the application\'s own page when it says so', () async {
      final String router = await _router('auth:\n  forgotPassword: /my-reset\n');
      expect(router, contains("forgotPassword: DVRouteTarget('/my-reset')"));
      expect(router, isNot(contains("forgotPassword: DVRouteTarget('/forgot-password')")));
    });

    test('is not there when reset is off and the application named none', () async {
      final String router = await _router('auth:\n  passwordReset: false\n');
      expect(router, isNot(contains('forgotPassword: DVRouteTarget')));
    });
  });

  group('account.g.dart', () {
    final String source = AccountGenerator.render(
      appName: 'Bank',
      passwordReset: true,
      resetPasswordPage: '/new-password',
    );

    test('installs the switch and the page the mail links to', () {
      expect(source, contains('const bool dartvelPasswordReset = true;'));
      expect(source, contains("const String dartvelResetPasswordPage = '/new-password';"));
      expect(source,
          contains('DVAuthEndpoints.usePasswordReset(enabled: dartvelPasswordReset, page: dartvelResetPasswordPage);'));
    });

    test('off is installed as off, so the endpoints answer 404', () {
      expect(AccountGenerator.render(appName: 'Bank', passwordReset: false),
          contains('const bool dartvelPasswordReset = false;'));
    });

    test('the mail carries the link in its body, and never in its subject', () {
      expect(source, contains('dartvelPasswordResetMail'));
      expect(source, contains('DVAuthEndpoints.useGeneratedPasswordResetMail(dartvelPasswordResetMail)'));
      final RegExpMatch subject = RegExp(r"subject: '([^']*)'").allMatches(source)
          .firstWhere((RegExpMatch m) => m.group(1)!.contains('Reset your password'));
      expect(subject.group(1), contains(r'$dartvelAccountAppName'));
      expect(subject.group(1), isNot(contains('link')));
      expect(source, contains(r'${reset.link}'));
    });

    test('a page path that is not a path is refused', () {
      expect(() => AccountGenerator.render(appName: 'Bank', resetPasswordPage: 'reset'),
          throwsArgumentError);
    });
  });
}
