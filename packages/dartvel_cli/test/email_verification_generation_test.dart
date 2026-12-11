// dartvel.auth.emailVerification, read by the generators: the page the
// mailed link opens, the policy the server enforces, and the mail.
//
// What the endpoints do is dartvel_core's email_verification_endpoints_test and
// the real generated server's account_wiring_backend_test. This pins what only
// the generators decide:
//  * a policy the build skipped or misread -- `required` read as `optional`
//    lets unconfirmed accounts in, `off` read as `optional` mails people who
//    asked for no mail;
//  * a confirm page that is behind the sign-in gate, so a person following the
//    link signed out is sent to sign in instead of confirming;
//  * the confirm page listed in navigation for everybody;
//  * the link in the subject of the mail, which mail clients show in
//    notifications and lists.
import 'dart:io';

import 'package:dartvel_cli/src/generators/account_generator.dart';
import 'package:dartvel_cli/src/generators/client_generator.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

Map<Object?, Object?> _dv(String yaml) => loadYaml(yaml) as YamlMap;

Future<String> _router(String config) async {
  final Directory root =
      await Directory.systemTemp.createTemp('dartvel_email_verification_');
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
  group('the policy', () {
    test('nothing declared is optional', () {
      expect(AccountGenerator.readEmailVerification(const <Object?, Object?>{}), 'optional');
      expect(AccountGenerator.readEmailVerification(_dv('auth:\n  pages: false\n')), 'optional');
    });

    test('off, optional and required are read as written', () {
      for (final String policy in <String>['off', 'optional', 'required']) {
        expect(
          AccountGenerator.readEmailVerification(_dv('auth:\n  emailVerification: $policy\n')),
          policy,
        );
      }
    });

    for (final String bad in <String>['on', 'true', 'Required', '1', 'yes', '""']) {
      test('"$bad" stops the build naming the key and the choices', () {
        expect(
          () => AccountGenerator.readEmailVerification(_dv('auth:\n  emailVerification: $bad\n')),
          throwsA(isA<StateError>()
              .having((StateError e) => e.message, 'message', contains('dartvel.auth.emailVerification'))
              .having((StateError e) => e.message, 'message', contains('optional'))),
        );
      });
    }

    test('an application with no accounts has no verification to configure', () {
      expect(AccountGenerator.readEmailVerification(_dv('auth: false\n')), 'off');
    });
  });

  group('the page', () {
    test('is served at /verify-email, open to somebody signed out, and handed the link\'s query', () async {
      final String router = await _router('{}');
      final String route = _route(router, '/verify-email');
      expect(route, contains('DV.Auth.VerifyEmailPage(query: state.uri.query)'));
      expect(route, isNot(contains('requireSession')),
          reason: 'a person opens the link from their mail, signed out');
    });

    test('is left out when verification is off', () async {
      final String router = await _router('auth:\n  emailVerification: off\n');
      expect(router, isNot(contains('/verify-email')));
      expect(router, isNot(contains('VerifyEmailPage')));
    });

    test('is left out of an application with no accounts', () async {
      expect(await _router('auth: false\n'), isNot(contains('VerifyEmailPage')));
    });

    test('can be placed at another path, which the server then mails links to', () async {
      final String router = await _router('auth:\n  pages:\n    verifyEmail: /confirm\n');
      expect(_route(router, '/confirm'), contains('VerifyEmailPage(query: state.uri.query)'));
      expect(router, isNot(contains("path: '/verify-email'")));
    });

    test('is not a navigation entry: it is where a link lands, not somewhere to go', () async {
      final String router = await _router('{}');
      final int at = router.indexOf('dartvelAccountPages');
      final String entries = router.substring(at, router.indexOf('];', at));
      expect(entries, contains('DVAccountPage.profile'));
      expect(entries, isNot(contains('verifyEmail')));
      expect(entries, isNot(contains('/verify-email')));
    });

    test('is not behind the sign-in gate in the list of guarded routes', () async {
      final String router = await _router('{}');
      final int at = router.indexOf('dartvelGuardedRoutes');
      final String guarded = router.substring(at, router.indexOf(';', at));
      expect(guarded, isNot(contains('/verify-email')));
    });
  });

  group('account.g.dart', () {
    final String source = AccountGenerator.render(
      appName: 'Bank',
      emailVerification: 'required',
      verifyEmailPage: '/confirm',
    );

    test('installs the policy and the page the mail links to', () {
      expect(source, contains('const DVEmailVerificationPolicy dartvelEmailVerification = DVEmailVerificationPolicy.required;'));
      expect(source, contains("const String dartvelVerifyEmailPage = '/confirm';"));
      expect(source, contains('DVAuthEndpoints.useEmailVerification(dartvelEmailVerification, page: dartvelVerifyEmailPage);'));
    });

    test('defaults to optional at /verify-email', () {
      final String plain = AccountGenerator.render(appName: 'Bank');
      expect(plain, contains('dartvelEmailVerification = DVEmailVerificationPolicy.optional;'));
      expect(plain, contains("const String dartvelVerifyEmailPage = '/verify-email';"));
    });

    test('off is installed as off, so the endpoints answer 404', () {
      expect(AccountGenerator.render(appName: 'Bank', emailVerification: 'off'),
          contains('dartvelEmailVerification = DVEmailVerificationPolicy.off;'));
    });

    test('the mail carries the link in its body and the application name in its subject, never the link in the subject', () {
      expect(source, contains('dartvelAddressConfirmationMail'));
      expect(source, contains('DVAuthEndpoints.useGeneratedAddressConfirmationMail(dartvelAddressConfirmationMail)'));
      final RegExpMatch subject = RegExp(r"subject: '([^']*)'").allMatches(source)
          .firstWhere((RegExpMatch m) => m.group(1)!.contains('Confirm your e-mail'));
      expect(subject.group(1), contains(r'$dartvelAccountAppName'));
      expect(subject.group(1), isNot(contains('link')));
      expect(source, contains(r'${confirmation.link}'));
    });

    test('a page path that is not a path is refused', () {
      expect(() => AccountGenerator.render(appName: 'Bank', verifyEmailPage: 'confirm'),
          throwsArgumentError);
      expect(() => AccountGenerator.render(appName: 'Bank', emailVerification: 'sometimes'),
          throwsArgumentError);
    });
  });
}
