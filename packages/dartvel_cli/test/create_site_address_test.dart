// `dartvel create` writes the project's real address, never a made-up one.
//
// Until 29 Dec 2026 the scaffold wrote `prodBackendHost: https://api.<name>.com`
// whatever the developer said, and `seo.siteUrl` falls back to that value, so
// a fresh project's sitemap and canonical links pointed at a host nobody owns
// even after `--domain acme.dev`. A Dartvel web-server binary serves the app
// and its API on one origin, so the production address is the domain itself.
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dartvel_cli/src/build/app_id.dart';
import 'package:dartvel_cli/src/commands/init_command.dart';
import 'package:dartvel_cli/src/config/dartvel_section.dart';
import 'package:dartvel_cli/src/templates/project_templates.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Directory _home({String? config}) {
  final Directory home = Directory.systemTemp.createTempSync('dv_site_home_');
  addTearDown(() => home.deleteSync(recursive: true));
  if (config != null) {
    File(p.join(home.path, '.dartvel', 'config.yaml'))
      ..createSync(recursive: true)
      ..writeAsStringSync(config);
  }
  return home;
}

void main() {
  group('dvSiteAddressFor', () {
    test('an organisation reads back as its domain', () {
      expect(dvSiteAddressFor(org: 'dev.dartvel'), 'https://dartvel.dev');
      expect(dvSiteAddressFor(org: 'digital.sigmadev'), 'https://sigmadev.digital');
    });

    test('underscores an organisation needed come back as hyphens', () {
      expect(dvSiteAddressFor(org: 'com.my_shop'), 'https://my-shop.com');
    });

    test('a domain wins over the organisation, written as the host alone', () {
      expect(dvSiteAddressFor(org: 'dev.other', domain: 'acme.dev'), 'https://acme.dev');
      expect(dvSiteAddressFor(org: 'dev.acme', domain: 'https://WWW.Acme.dev/about?x=1'), 'https://www.acme.dev');
      expect(dvSiteAddressFor(org: 'dev.acme', domain: 'shop.acme.dev:443'), 'https://shop.acme.dev');
    });
  });

  group('dvCreateDomain', () {
    test('--domain is the domain', () {
      expect(dvCreateDomain(domain: 'acme.dev', home: _home().path), 'acme.dev');
    });

    test('--org alone leaves the domain to the organisation', () {
      expect(dvCreateDomain(org: 'dev.acme', home: _home(config: 'domain: other.dev\n').path), isNull);
    });

    test('with neither, the developer\'s configured domain is used', () {
      expect(dvCreateDomain(home: _home(config: 'domain: acme.dev\n').path), 'acme.dev');
    });

    test('a configured organisation outranks a configured domain, as it does for the id', () {
      expect(dvCreateDomain(home: _home(config: 'org: dev.acme\ndomain: other.dev\n').path), isNull);
    });
  });

  group('the scaffold pubspec', () {
    test('writes the organisation\'s domain, not api.<name>.com', () {
      final String pubspec = ProjectTemplates.pubspecTemplate(name: 'probe', org: 'dev.dartvel');
      expect(pubspec, contains('prodBackendHost: https://dartvel.dev\n'));
      expect(pubspec, isNot(contains('api.')));
    });

    test('writes the domain it is given', () {
      final String pubspec = ProjectTemplates.pubspecTemplate(name: 'probe', org: 'dev.acme', domain: 'www.acme.dev');
      expect(pubspec, contains('prodBackendHost: https://www.acme.dev\n'));
    });

    test('the site address the build uses is that domain', () {
      final Directory root = Directory.systemTemp.createTempSync('dv_site_seo_');
      addTearDown(() => root.deleteSync(recursive: true));
      File(p.join(root.path, 'pubspec.yaml'))
          .writeAsStringSync(ProjectTemplates.pubspecTemplate(name: 'probe', org: 'dev.acme', domain: 'acme.dev'));
      final Map<Object?, Object?> seo = (dvDartvelSection(root.path).values['seo'] as Map).cast<Object?, Object?>();
      expect(seo['siteUrl'], 'https://acme.dev');
    });
  });

  test('create --domain writes https://<domain> as the production address', () async {
    final Directory parent = Directory.systemTemp.createTempSync('dv_create_domain_');
    addTearDown(() => parent.deleteSync(recursive: true));
    final String target = p.join(parent.path, 'shop');
    final CommandRunner<void> runner = CommandRunner<void>('dartvel', 'x')..addCommand(InitCommand(home: _home().path));
    final int before = exitCode;
    await runner.run(<String>['create', target, '--domain', 'acme-shop.dev', '--template', 'blank']);
    expect(exitCode, before);
    final String pubspec = File(p.join(target, 'pubspec.yaml')).readAsStringSync();
    expect(pubspec, contains('prodBackendHost: https://acme-shop.dev\n'));
    expect(pubspec, contains('id: dev.acme_shop.shop'));
    expect(pubspec, isNot(contains('api.')));
  }, timeout: const Timeout(Duration(minutes: 4)));

  test('create --org com.acme_works writes https://acme-works.com', () async {
    final Directory parent = Directory.systemTemp.createTempSync('dv_create_org_');
    addTearDown(() => parent.deleteSync(recursive: true));
    final String target = p.join(parent.path, 'shop');
    final CommandRunner<void> runner = CommandRunner<void>('dartvel', 'x')..addCommand(InitCommand(home: _home().path));
    final int before = exitCode;
    await runner.run(<String>['create', target, '--org', 'com.acme_works', '--template', 'blank']);
    expect(exitCode, before);
    expect(File(p.join(target, 'pubspec.yaml')).readAsStringSync(), contains('prodBackendHost: https://acme-works.com\n'));
  }, timeout: const Timeout(Duration(minutes: 4)));
}
